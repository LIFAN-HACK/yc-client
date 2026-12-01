//! While someone controls this computer, keep its own speakers quiet so the people sitting
//! next to it are not disturbed. The sound sent to the controller is captured before the
//! output volume applies (WASAPI loopback on Windows, ScreenCaptureKit on macOS), so the
//! controller still hears it and sets their own volume. On unless the option
//! `enable-quiet-host` is "N" on the controlled computer.

use hbb_common::{
    config::{Config, LocalConfig},
    log,
};
use std::sync::Mutex;

const OPTION: &str = "enable-quiet-host";
// Set while this program has muted speakers that were audible before, so that an unclean
// exit cannot leave them muted for good.
const HELD_MARK: &str = "yc-quiet-host-held";

// Some(were the speakers already muted) while an incoming session holds them quiet.
static HELD: Mutex<Option<bool>> = Mutex::new(None);

/// Called from the incoming-session bookkeeping thread with the number of sessions that
/// show this computer's screen.
pub fn on_sessions_changed(remote_count: usize) {
    let mut held = HELD.lock().unwrap();
    if remote_count > 0 {
        if held.is_some() || !Config::get_bool_option(OPTION) {
            return;
        }
        let Some(mut was_muted) = platform::muted() else {
            log::warn!("quiet host: cannot read the speakers' state, leaving them alone");
            return;
        };
        // A mark left by a run that ended while holding the mute: they were audible before it.
        if LocalConfig::get_option(HELD_MARK) == "Y" {
            was_muted = false;
        }
        if !was_muted {
            LocalConfig::set_option(HELD_MARK.to_owned(), "Y".to_owned());
            if !platform::set_muted(true) {
                log::warn!("quiet host: failed to mute the speakers");
            }
        }
        *held = Some(was_muted);
        log::info!("quiet host: speakers held quiet for the incoming session");
    } else if let Some(was_muted) = held.take() {
        if !was_muted {
            platform::set_muted(false);
            LocalConfig::set_option(HELD_MARK.to_owned(), "".to_owned());
        }
        log::info!("quiet host: speakers given back");
    }
}

/// At start-up: give the speakers back if an earlier run ended while holding them quiet.
pub fn recover() {
    if LocalConfig::get_option(HELD_MARK) == "Y" && HELD.lock().unwrap().is_none() {
        platform::set_muted(false);
        LocalConfig::set_option(HELD_MARK.to_owned(), "".to_owned());
        log::info!("quiet host: speakers given back after an unclean exit");
    }
}

#[cfg(target_os = "macos")]
mod platform {
    use std::process::Command;

    pub fn muted() -> Option<bool> {
        let output = Command::new("/usr/bin/osascript")
            .args(["-e", "output muted of (get volume settings)"])
            .output()
            .ok()?;
        match String::from_utf8_lossy(&output.stdout).trim() {
            "true" => Some(true),
            "false" => Some(false),
            // "missing value": an output device without a mute switch.
            _ => None,
        }
    }

    pub fn set_muted(muted: bool) -> bool {
        let script = if muted {
            "set volume with output muted"
        } else {
            "set volume without output muted"
        };
        Command::new("/usr/bin/osascript")
            .args(["-e", script])
            .status()
            .map(|status| status.success())
            .unwrap_or(false)
    }
}

#[cfg(windows)]
mod platform {
    use std::ptr::{null, null_mut};
    use winapi::{
        shared::{minwindef::BOOL, winerror::SUCCEEDED},
        um::{
            combaseapi::{CoCreateInstance, CoInitializeEx, CoUninitialize, CLSCTX_ALL},
            endpointvolume::IAudioEndpointVolume,
            mmdeviceapi::{
                eConsole, eRender, CLSID_MMDeviceEnumerator, IMMDevice, IMMDeviceEnumerator,
            },
            objbase::COINIT_MULTITHREADED,
        },
        Interface,
    };

    // Runs `f` with the volume control of the default output device.
    fn with_volume<T>(f: impl FnOnce(&IAudioEndpointVolume) -> Option<T>) -> Option<T> {
        unsafe {
            let init = CoInitializeEx(null_mut(), COINIT_MULTITHREADED);
            let mut result = None;
            let mut enumerator: *mut IMMDeviceEnumerator = null_mut();
            let hr = CoCreateInstance(
                &CLSID_MMDeviceEnumerator,
                null_mut(),
                CLSCTX_ALL,
                &IMMDeviceEnumerator::uuidof(),
                &mut enumerator as *mut _ as *mut _,
            );
            if SUCCEEDED(hr) && !enumerator.is_null() {
                let mut device: *mut IMMDevice = null_mut();
                let hr = (*enumerator).GetDefaultAudioEndpoint(eRender, eConsole, &mut device);
                if SUCCEEDED(hr) && !device.is_null() {
                    let mut volume: *mut IAudioEndpointVolume = null_mut();
                    let hr = (*device).Activate(
                        &IAudioEndpointVolume::uuidof(),
                        CLSCTX_ALL,
                        null_mut(),
                        &mut volume as *mut _ as *mut _,
                    );
                    if SUCCEEDED(hr) && !volume.is_null() {
                        result = f(&*volume);
                        (*volume).Release();
                    }
                    (*device).Release();
                }
                (*enumerator).Release();
            }
            // Only undo an initialisation this call made; the thread may have had its own.
            if SUCCEEDED(init) {
                CoUninitialize();
            }
            result
        }
    }

    pub fn muted() -> Option<bool> {
        with_volume(|volume| unsafe {
            let mut muted: BOOL = 0;
            if SUCCEEDED(volume.GetMute(&mut muted)) {
                Some(muted != 0)
            } else {
                None
            }
        })
    }

    pub fn set_muted(muted: bool) -> bool {
        with_volume(|volume| unsafe { Some(SUCCEEDED(volume.SetMute(muted as BOOL, null()))) })
            .unwrap_or(false)
    }
}

#[cfg(not(any(windows, target_os = "macos")))]
mod platform {
    pub fn muted() -> Option<bool> {
        None
    }

    pub fn set_muted(_muted: bool) -> bool {
        false
    }
}
