//! OpenDesk's own update source: signed release metadata published next to the installers
//! on the team's server, in the layout `update_metadata` already verifies.

use crate::update_metadata::{UpdateArtifactQuery, VerifiedUpdateArtifact};
use hbb_common::{bail, config::Config, ResultType};
use std::{io::Read, time::Duration};

const METADATA_FILE: &str = "opendesk-update.json";
const HTTP_TIMEOUT: Duration = Duration::from_secs(30);
const METADATA_MAX_BYTES: u64 = 1024 * 1024;

/// `https://<team server>/dl/`: where installers and their signed metadata are published.
/// None when this client has no HTTPS account server to ask.
pub(crate) fn download_prefix() -> Option<String> {
    let api = crate::common::get_api_server(
        Config::get_option("api-server"),
        Config::get_option("custom-rendezvous-server"),
    );
    if !api.starts_with("https://") {
        return None;
    }
    Some(format!("{}/dl/", api.trim_end_matches('/')))
}

/// The address a release is announced under. Its last segment is the version, which is
/// how the UI reads the new version back out of the update URL.
pub(crate) fn release_url(version: &str) -> Option<String> {
    Some(format!("{}v/{}", download_prefix()?, version))
}

pub(crate) fn is_release_url(url: &str) -> bool {
    match download_prefix() {
        Some(prefix) => url.starts_with(&format!("{}v/", prefix)),
        None => false,
    }
}

fn fetch(url: &str) -> ResultType<Vec<u8>> {
    let client = crate::hbbs_http::create_http_client_with_url_strict(url)?;
    let response = client.get(url).timeout(HTTP_TIMEOUT).send()?;
    if !response.status().is_success() {
        bail!("Failed to download {}: {}", url, response.status());
    }
    let mut limited = response.take(METADATA_MAX_BYTES + 1);
    let mut bytes = Vec::new();
    limited.read_to_end(&mut bytes)?;
    if bytes.len() as u64 > METADATA_MAX_BYTES {
        bail!("Update metadata is larger than {} bytes", METADATA_MAX_BYTES);
    }
    Ok(bytes)
}

/// Downloads and verifies the metadata of the release the server announces, and returns
/// the installer in it that fits `query`.
pub(crate) fn latest_artifact(query: UpdateArtifactQuery<'_>) -> ResultType<VerifiedUpdateArtifact> {
    let Some(prefix) = download_prefix() else {
        bail!("No HTTPS account server to check for updates");
    };
    let metadata_url = format!("{}{}", prefix, METADATA_FILE);
    let metadata = fetch(&metadata_url)?;
    let signature = fetch(&format!("{}.sig", metadata_url))?;
    crate::update_metadata::verify_latest_update_metadata(&metadata, &signature, &prefix, query)
}
