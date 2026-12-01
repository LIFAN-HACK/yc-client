import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/yc_team.dart';
import 'package:window_manager/window_manager.dart';

const _panel = Color(0xFF1A1719);
const _raised = Color(0xFF262124);
const _line = Color(0xFF2E2A2D);
const _text = Color(0xFFF5EFEA);
const _sub = Color(0xFFB3A9A3);
const _online = Color(0xFF5FD38D);
const _danger = Color(0xFFFF8A8A);

const double _cardHeight = 76;
const double _gap = 8;
const double _pad = 10;
const double _width = 340;
const double _chipRow = 34;

/// When each connection was first seen, so a card keeps its timer across rebuilds.
final Map<int, DateTime> _since = {};

/// Names the account gives its devices, looked up once per process.
Map<String, String>? _names;
Future<void>? _loadingNames;

/// The controlled side's view of who is connected: one small card per connection in the
/// corner of the screen, in place of the stock window of permission buttons. A card opens
/// into switches for what that connection may do; a team member needs no approval.
class YcCmCards extends StatefulWidget {
  final List<Client> clients;
  const YcCmCards({Key? key, required this.clients}) : super(key: key);

  /// True when every connection is one the card can show: none waits for approval.
  static bool canShow(List<Client> clients) =>
      clients.isNotEmpty &&
      clients.every((c) => c.authorized || c.disconnected);

  @override
  State<YcCmCards> createState() => _YcCmCardsState();
}

class _YcCmCardsState extends State<YcCmCards> {
  Timer? _tick;
  Size? _applied;
  final Set<int> _open = {};

  // What a connection may do, as the core names it, and how to read and set it on a client.
  List<_Perm> _perms(Client c) => [
        if (!c.isFileTransfer &&
            !c.isTerminal &&
            bind.mainGetBuildinOption(
                    key: kOptionEnablePermChangeInAcceptWindow) !=
                'N') ...[
          _Perm('keyboard', '键鼠', c.keyboard, (v) => c.keyboard = v),
          _Perm('clipboard', '剪贴板', c.clipboard, (v) => c.clipboard = v),
          _Perm('audio', '声音', c.audio, (v) => c.audio = v),
          _Perm('file', '文件', c.file, (v) => c.file = v),
          _Perm('restart', '重启', c.restart, (v) => c.restart = v),
          _Perm('recording', '录屏', c.recording, (v) => c.recording = v),
          if (isWindows)
            _Perm(
                'block_input', '禁本机键鼠', c.blockInput, (v) => c.blockInput = v),
          if (bind.mainSupportedPrivacyModeImpls() != '[]')
            _Perm(
                'privacy_mode', '防窥', c.privacyMode, (v) => c.privacyMode = v),
        ],
      ];

  bool _expanded(Client c) =>
      _open.contains(c.id) && !c.disconnected && _perms(c).isNotEmpty;

  double _heightOf(Client c) =>
      _cardHeight +
      (_expanded(c) ? (_perms(c).length / 4).ceil() * _chipRow + 10 : 0);

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _loadingNames ??= _loadNames();
    _loadingNames!.then((_) {
      if (mounted) setState(() {});
    });
  }

  static Future<void> _loadNames() async {
    try {
      final list = await YcTeam.devices();
      _names = {for (final d in list) d.id: d.name};
    } catch (_) {
      _names = {};
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    // The stock layout needs its own size back if it takes over again.
    windowManager.setSizeAlignment(
        kConnectionManagerWindowSizeClosedChat, Alignment.topRight);
    super.dispose();
  }

  void _fitWindow(List<Client> clients) {
    final size = Size(
        _width,
        _pad * 2 +
            clients.fold<double>(0, (h, c) => h + _heightOf(c)) +
            (clients.length - 1) * _gap);
    if (_applied == size) return;
    _applied = size;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      windowManager.setSizeAlignment(size, Alignment.bottomRight);
    });
  }

  @override
  Widget build(BuildContext context) {
    final clients = widget.clients;
    _fitWindow(clients);
    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanStart: (_) => windowManager.startDragging(),
        child: Container(
          color: const Color(0xFF121014),
          padding: const EdgeInsets.all(_pad),
          child: Column(children: [
            for (var i = 0; i < clients.length; i++) ...[
              if (i > 0) const SizedBox(height: _gap),
              _card(clients[i]),
            ],
          ]),
        ),
      ),
    );
  }

  String _elapsed(Client c) {
    final start = _since.putIfAbsent(c.id, () => DateTime.now());
    final s = DateTime.now().difference(start).inSeconds;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(s ~/ 3600)}:${two(s ~/ 60 % 60)}:${two(s % 60)}';
  }

  Widget _card(Client c) {
    final name = (_names?[c.peerId] ?? '').isNotEmpty
        ? _names![c.peerId]!
        : (c.name.isNotEmpty ? c.name : c.peerId);
    final String doing;
    if (c.disconnected) {
      doing = '已断开';
    } else if (c.isFileTransfer) {
      doing = '正在传输文件';
    } else if (c.isTerminal) {
      doing = '正在使用终端';
    } else if (c.isViewCamera) {
      doing = '正在查看摄像头';
    } else if (!c.keyboard) {
      doing = '正在观看本机';
    } else {
      doing = '正在控制本机';
    }
    final perms = _perms(c);
    return Container(
      height: _heightOf(c),
      padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(children: [
        SizedBox(
            height: _cardHeight - 2,
            child: Row(children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                    color: c.disconnected ? _sub : _online,
                    shape: BoxShape.circle),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$name $doing',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _text)),
                    const SizedBox(height: 4),
                    Text(c.disconnected ? '连接已结束' : '同一账号的设备 · ${_elapsed(c)}',
                        style: const TextStyle(
                            fontSize: 12,
                            color: _sub,
                            fontFeatures: [FontFeature.tabularFigures()])),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (!c.disconnected && perms.isNotEmpty)
                IconButton(
                  tooltip: '权限',
                  splashRadius: 15,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  icon: Icon(
                      _open.contains(c.id)
                          ? Icons.expand_less_rounded
                          : Icons.tune_rounded,
                      size: 17,
                      color: _sub),
                  onPressed: () => setState(() {
                    if (!_open.remove(c.id)) _open.add(c.id);
                  }),
                ),
              const SizedBox(width: 4),
              Material(
                color: _raised,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => c.disconnected ? _remove(c) : _disconnect(c),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Text(c.disconnected ? '关闭' : '断开',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: c.disconnected ? _sub : _danger)),
                  ),
                ),
              ),
            ])),
        if (_expanded(c))
          for (var i = 0; i < perms.length; i += 4)
            SizedBox(
              height: _chipRow,
              child: Row(children: [
                for (var j = i; j < i + 4; j++)
                  Expanded(
                      child: j < perms.length
                          ? _chip(c, perms[j])
                          : const SizedBox()),
              ]),
            ),
      ]),
    );
  }

  Widget _chip(Client c, _Perm p) {
    return Padding(
      padding: const EdgeInsets.only(right: 4, bottom: 6),
      child: Material(
        color: p.on ? const Color(0xFF3A2A25) : _raised,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            bind.cmSwitchPermission(connId: c.id, name: p.name, enabled: !p.on);
            setState(() => p.set(!p.on));
          },
          child: Center(
            child: Text(p.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: p.on ? FontWeight.w600 : FontWeight.w400,
                    color: p.on ? const Color(0xFFF7A27F) : _sub)),
          ),
        ),
      ),
    );
  }

  void _disconnect(Client c) {
    bind.cmCloseConnection(connId: c.id);
  }

  Future<void> _remove(Client c) async {
    _since.remove(c.id);
    await bind.cmRemoveDisconnectedConnection(connId: c.id);
    if (await bind.cmGetClientsLength() == 0) {
      windowManager.close();
    }
  }
}

class _Perm {
  final String name;
  final String label;
  final bool on;
  final void Function(bool) set;
  const _Perm(this.name, this.label, this.on, this.set);
}
