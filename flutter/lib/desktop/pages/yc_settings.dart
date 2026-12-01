import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/page_body.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/update_progress.dart';
import 'package:flutter_hbb/mobile/widgets/dialog.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/shortcut_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

/// Server option read by the controlled side (src/yc_quiet.rs): on unless "N".
const kYcQuietHost = 'enable-quiet-host';

enum YcSettingsTab { general, security, keyboard, network }

/// OpenDesk's settings: four pages of plain rows, in place of the stock tabs. What has no
/// row here stays reachable through 高级设置, which shows the stock pages.
class YcSettings extends StatefulWidget {
  final YcSettingsTab initial;
  final VoidCallback onBack;
  final VoidCallback onAdvanced;
  final VoidCallback onProxy;
  const YcSettings(
      {Key? key,
      this.initial = YcSettingsTab.general,
      required this.onBack,
      required this.onAdvanced,
      required this.onProxy})
      : super(key: key);

  @override
  State<YcSettings> createState() => _YcSettingsState();
}

class _YcSettingsState extends State<YcSettings> {
  late YcSettingsTab _tab = widget.initial;

  // Rows that decide who may control this computer, or where it connects, need the same
  // unlock as the stock pages when the client is installed.
  bool _locked = bind.mainIsInstalled();
  final GlobalKey<KeyboardShortcutsPageBodyState> _shortcutsKey = GlobalKey();

  static const _tabs = {
    YcSettingsTab.general: ['常规', Icons.settings_outlined],
    YcSettingsTab.security: ['安全', Icons.lock_outline_rounded],
    YcSettingsTab.keyboard: ['键盘', Icons.keyboard_outlined],
    YcSettingsTab.network: ['网络', Icons.public_rounded],
  };

  bool get _dark => Theme.of(context).brightness == Brightness.dark;
  Color get _card => _dark ? const Color(0xFF1A1719) : Colors.white;
  Color get _line => _dark ? const Color(0xFF2A2629) : const Color(0xFFE6E6E6);
  Color get _text => _dark ? const Color(0xFFF5EFEA) : const Color(0xFF1C1C1C);
  Color get _sub => _dark ? const Color(0xFF8C827C) : const Color(0xFF808080);
  Color get _picked =>
      _dark ? const Color(0xFF231F22) : const Color(0xFFEDEDED);
  static const _accent = Color(0xFFF28C6B);

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      _topBar(),
      Container(height: 1, color: _line),
      Expanded(
        child: _tab == YcSettingsTab.keyboard
            ? _keyboard()
            : SingleChildScrollView(
                key: ValueKey(_tab),
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _page()),
                    ),
                  ),
                ),
              ),
      ),
    ]);
  }

  List<Widget> _page() {
    switch (_tab) {
      case YcSettingsTab.general:
        return _general();
      case YcSettingsTab.security:
        return _security();
      case YcSettingsTab.network:
        return _network();
      case YcSettingsTab.keyboard:
        return const [];
    }
  }

  Widget _topBar() {
    return SizedBox(
      height: 76,
      child: Stack(alignment: Alignment.center, children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: IconButton(
              tooltip: '返回',
              splashRadius: 18,
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              onPressed: widget.onBack,
            ),
          ),
        ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (final e in _tabs.entries) _tabButton(e.key, e.value),
        ]),
      ]),
    );
  }

  Widget _tabButton(YcSettingsTab tab, List<Object> info) {
    final selected = tab == _tab;
    final color = selected ? _accent : _sub;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: selected ? _picked : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _tab = tab),
          child: SizedBox(
            width: 68,
            height: 56,
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(info[1] as IconData, size: 22, color: color),
                  const SizedBox(height: 4),
                  Text(info[0] as String,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w400,
                          color: color)),
                ]),
          ),
        ),
      ),
    );
  }

  // ---------- building blocks ----------

  Widget _group(List<Widget> rows, {String? title, String? note}) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: _line));
      }
      children.add(rows[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
                child: Text(title,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _text)),
              ),
            if (note != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: Text(note, style: TextStyle(fontSize: 12, color: _sub)),
              ),
            Container(
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _line),
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children),
            ),
          ]),
    );
  }

  Widget _row(String label,
      {String? note, Widget? trailing, VoidCallback? onTap, bool enabled = true}) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 13.5, color: enabled ? _text : _sub)),
                if (note != null) ...[
                  const SizedBox(height: 3),
                  Text(note,
                      style: TextStyle(fontSize: 12, height: 1.4, color: _sub)),
                ],
              ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing],
      ]),
    );
    if (onTap == null) return row;
    return InkWell(
        borderRadius: BorderRadius.circular(10), onTap: onTap, child: row);
  }

  Widget _switch(String label, bool value, Future<void> Function(bool)? onChanged,
      {String? note}) {
    return _row(label,
        note: note,
        enabled: onChanged != null,
        trailing: Switch(
          value: value,
          activeColor: _accent,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onChanged: onChanged == null
              ? null
              : (v) async {
                  await onChanged(v);
                  if (mounted) setState(() {});
                },
        ));
  }

  /// A switch over one stored option; `server` ones belong to the controlled side.
  Widget _option(String label, String key,
      {String? note, bool server = true, bool enabled = true, bool? shown}) {
    final value = shown ??
        (server
            ? mainGetBoolOptionSync(key)
            : mainGetLocalBoolOptionSync(key));
    final editable = enabled && shown == null && !isOptionFixed(key);
    return _switch(
        label,
        value,
        editable
            ? (v) =>
                server ? mainSetBoolOption(key, v) : mainSetLocalBoolOption(key, v)
            : null,
        note: note);
  }

  Widget _button(String label, VoidCallback? onPressed) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: _text,
          side: BorderSide(color: _line),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          minimumSize: const Size(0, 32),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: onPressed,
        child: Text(label, style: const TextStyle(fontSize: 12.5)),
      );

  Widget _chevron() => Icon(Icons.chevron_right_rounded, size: 18, color: _sub);

  Future<void> _unlock() async {
    final pin = bind.mainGetUnlockPin();
    if (pin.isEmpty || isUnlockPinDisabled()) {
      if (await callMainCheckSuperUserPermission()) {
        if (mounted) setState(() => _locked = false);
      }
    } else {
      checkUnlockPinDialog(pin, () {
        if (mounted) setState(() => _locked = false);
      });
    }
  }

  Widget _unlockRow() => _group([
        _row('设置已锁定',
            note: '这一页影响谁能控制这台电脑、连到哪里，修改前需要管理员确认。',
            trailing: _button('解锁', _unlock)),
      ]);

  // ---------- pages ----------

  List<Widget> _general() {
    final canUpdateSilently =
        (isWindows || isMacOS) && bind.mainIsInstalled();
    return [
      _group([
        _option('控制别的电脑时保持唤醒', kOptionKeepAwakeDuringOutgoingSessions,
            server: false),
        _option('关闭多个远控标签前先确认', kOptionEnableConfirmClosingTabs,
            server: false),
      ]),
      _group([
        if (canUpdateSilently)
          _option('自动更新', kOptionAllowAutoUpdate,
              note: isMacOS
                  ? '没有远程连接时，自动换成新版本。先手动更新一次，确认屏幕录制和辅助功能权限还在，再打开。'
                  : '没有远程连接时，自动换成新版本。'),
        _option('启动时检查更新', kOptionEnableCheckUpdate, server: false),
        Obx(() {
          final url = stateGlobal.updateUrl.value;
          return futureBuilder(
              future: bind.mainGetVersion(),
              hasData: (v) => _row('版本',
                  note: url.isEmpty
                      ? '当前 $v'
                      : '当前 $v，有新版本 ${bind.mainGetNewVersion()}',
                  trailing: url.isEmpty
                      ? _button('检查更新', _checkUpdate)
                      : _button('立即更新', () => handleUpdate(url))));
        }),
      ]),
      _recording(),
      _group([
        _row('高级设置',
            note: '语言、主题、编码、声音输入、打印机、账号等其余选项。',
            trailing: _chevron(),
            onTap: widget.onAdvanced),
      ]),
    ];
  }

  Future<void> _checkUpdate() async {
    showToast('正在检查更新…');
    bind.mainGetSoftwareUpdateUrl();
    await Future.delayed(const Duration(seconds: 6));
    if (!mounted || stateGlobal.updateUrl.value.isNotEmpty) return;
    showToast('没有发现新版本');
  }

  Widget _recording() {
    final dir = bind.mainVideoSaveDirectory(root: false);
    return _group([
            _row('录屏保存位置',
                note: dir,
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  _button(
                      '修改路径',
                      isOptionFixed(kOptionVideoSaveDirectory)
                          ? null
                          : () async {
                              final picked = await FilePicker.platform
                                  .getDirectoryPath(
                                      initialDirectory:
                                          await Directory(dir).exists()
                                              ? dir
                                              : null);
                              if (picked == null) return;
                              await bind.mainSetLocalOption(
                                  key: kOptionVideoSaveDirectory,
                                  value: picked);
                              if (mounted) setState(() {});
                            }),
                  const SizedBox(width: 8),
                  _button('打开文件夹', () async {
                    if (await Directory(dir).exists()) {
                      launchUrl(Uri.file(dir));
                    } else {
                      showToast('还没有录屏，文件夹尚未创建');
                    }
                  }),
                ])),
    ]);
  }

  List<Widget> _security() {
    final edit = !_locked;
    final stopped = Get.isRegistered<RxBool>(tag: 'stop-service')
        ? Get.find<RxBool>(tag: 'stop-service')
        : false.obs;
    final mode = bind.mainGetOptionSync(key: kOptionAccessMode);
    // 完全控制 and 仅观看 override the single permissions below.
    final bool? shown = mode == 'full' ? true : (mode == 'view' ? false : null);
    return [
      if (_locked) _unlockRow(),
      _group([
        Obx(() => _switch(
            '允许远程控制这台电脑',
            !stopped.value,
            edit ? (v) => _allowControl(v) : null,
            note: '关闭后，这台电脑在其他设备上显示为离线，直到有人在本机重新打开。')),
        _option('被控时本机静音', kYcQuietHost,
            enabled: edit, note: '喇叭不出声，声音仍然传到控制端。'),
        _option('被控时保持唤醒', kOptionKeepAwakeDuringIncomingSessions,
            enabled: edit, note: '防止电脑睡眠，导致远程中断。'),
        if (bind.mainIsInstalled() && !isUnlockPinDisabled())
          _row('客户端锁定',
              note: '用一个 PIN 码保护设置，防止被修改。',
              enabled: edit,
              trailing: _button(
                  bind.mainGetUnlockPin().isEmpty ? '设置' : '修改',
                  edit
                      ? () => changeUnlockPinDialog(bind.mainGetUnlockPin(),
                              () {
                            if (mounted) setState(() {});
                          })
                      : null)),
      ]),
      _group([
        _row('权限',
            enabled: edit,
            trailing: DropdownButton<String>(
              value: mode == 'full' || mode == 'view' ? mode : '',
              underline: const SizedBox(),
              isDense: true,
              style: TextStyle(fontSize: 13, color: _text),
              dropdownColor: _card,
              items: const [
                DropdownMenuItem(value: '', child: Text('自定义')),
                DropdownMenuItem(value: 'full', child: Text('完全控制')),
                DropdownMenuItem(value: 'view', child: Text('仅观看')),
              ],
              onChanged: edit && !isOptionFixed(kOptionAccessMode)
                  ? (v) async {
                      await bind.mainSetOption(
                          key: kOptionAccessMode, value: v ?? '');
                      if (mounted) setState(() {});
                    }
                  : null,
            )),
        _option('键盘和鼠标', kOptionEnableKeyboard, enabled: edit, shown: shown),
        _option('剪贴板', kOptionEnableClipboard, enabled: edit, shown: shown),
        _option('文件传输', kOptionEnableFileTransfer,
            enabled: edit, shown: shown),
        _option('声音', kOptionEnableAudio, enabled: edit, shown: shown),
        _option('摄像头', kOptionEnableCamera, enabled: edit, shown: shown),
        _option('终端', kOptionEnableTerminal, enabled: edit, shown: shown),
        _option('端口映射', kOptionEnableTunnel, enabled: edit, shown: shown),
        _option('远程重启', kOptionEnableRemoteRestart,
            enabled: edit, shown: shown),
        _option('录屏', kOptionEnableRecordSession,
            enabled: edit, shown: shown),
        if (isWindows)
          _option('禁止本机键鼠', kOptionEnableBlockInput,
              enabled: edit, shown: shown),
        if (bind.mainSupportedPrivacyModeImpls() != '[]')
          _option('防窥模式', kOptionEnablePrivacyMode,
              enabled: edit, shown: shown),
        _option('修改本机的远控设置', kOptionAllowRemoteConfigModification,
            enabled: edit, shown: shown),
      ], title: '控制端可以做什么', note: '对方连上这台电脑后，允许使用的功能。'),
    ];
  }

  Future<void> _allowControl(bool allow) async {
    if (!allow) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('关闭远程控制？', style: TextStyle(fontSize: 16)),
          content: const Text('关闭后，其他设备就连不上这台电脑了，只能有人在本机重新打开。'),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('取消')),
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('关闭')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await start_service(allow);
  }

  Widget _keyboard() {
    final enabled = ShortcutModel.isEnabled();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _group([
                  _switch('启用功能快捷键', enabled,
                      (v) => ShortcutModel.setEnabled(v),
                      note: '远控时按下这些快捷键，只在本机触发功能，不会发送到被控端。'),
                  if (enabled)
                    _switch(
                        '快捷键同时发送到被控端',
                        ShortcutModel.isPassThrough(),
                        (v) => ShortcutModel.setPassThrough(v)),
                  if (enabled)
                    _row('恢复默认快捷键',
                        trailing: _button(
                            '恢复',
                            () => _shortcutsKey.currentState
                                ?.resetToDefaultsWithConfirm())),
                ]),
                if (enabled)
                  Expanded(
                    child: KeyboardShortcutsPageBody(
                        key: _shortcutsKey,
                        compact: true,
                        showMasterToggles: false),
                  ),
              ]),
        ),
      ),
    );
  }

  List<Widget> _network() {
    final edit = !_locked;
    final hideServer =
        bind.mainGetBuildinOption(key: kOptionHideServerSetting) == 'Y';
    final hideProxy =
        bind.mainGetBuildinOption(key: kOptionHideProxySetting) == 'Y';
    return [
      if (_locked) _unlockRow(),
      _group([
        if (!hideProxy)
          _row('代理设置',
              enabled: edit,
              trailing: _chevron(),
              onTap: edit ? widget.onProxy : null),
        if (!hideServer)
          _row('服务器',
              note: '安装包已经填好，一般不用改。填错会连不上。',
              enabled: edit,
              trailing: _chevron(),
              onTap: edit
                  ? () => showServerSettings(gFFI.dialogManager, (f) {
                        if (mounted) setState(f);
                      })
                  : null),
      ]),
      _group([
        _option('尝试 UDP 直连', kOptionEnableUdpPunch, server: false),
        _option('尝试 IPv6 直连', kOptionEnableIpv6Punch, server: false),
      ], title: '连接方式', note: '现在由服务器统一安排走中转，这两项一般不用改。'),
    ];
  }
}
