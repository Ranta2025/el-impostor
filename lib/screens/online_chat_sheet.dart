import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online/stage.dart';
import 'online_voice_panel.dart';

class OnlineChatSheet extends StatefulWidget {
  const OnlineChatSheet({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineChatSheet> createState() => _OnlineChatSheetState();
}

class _OnlineChatSheetState extends State<OnlineChatSheet> {
  final TextEditingController _inputController = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant OnlineChatSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _inputController.dispose();
    super.dispose();
  }

  void _send() {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    widget.controller.sendChat(text);
    _inputController.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = widget.controller;
    final trimmed = _inputController.text.trim();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final height = (MediaQuery.of(context).size.height - keyboard) * 0.86;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: p.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: p.edge, width: 1.5),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Charla', style: titleStyle(p, size: 24)),
                  ),
                  GlassIconButton(
                    icon: Icon(Icons.close, size: 18, color: p.foreground),
                    tooltip: 'Cerrar chat',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // With the keyboard up the messages need the room.
              if (keyboard == 0) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: height * 0.45),
                  child: SingleChildScrollView(
                    child: OnlineVoicePanel(controller: controller),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Expanded(
                child: controller.chat.isEmpty
                    ? Center(
                        child: Text(
                          'Todavía no hay mensajes.',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: p.soft,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: controller.chat.length,
                        itemBuilder: (context, index) {
                          final entry = controller.chat[index];
                          if (entry.isSystem) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                entry.text,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: p.dim,
                                ),
                              ),
                            );
                          }
                          final mine = entry.playerId == controller.playerId;
                          final bubble = Container(
                            constraints: const BoxConstraints(maxWidth: 280),
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: mine ? p.accent : p.glass,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: mine ? p.cardInk : p.edge,
                                width: 1.2,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  mine ? 'Vos' : (entry.name ?? ''),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
                                    color: mine ? p.onAccent : p.soft,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  entry.text,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.25,
                                    fontWeight: FontWeight.w700,
                                    color: mine ? p.onAccent : p.foreground,
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (mine) {
                            return Align(
                              alignment: Alignment.centerRight,
                              child: bubble,
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              OnlineSuspect(
                                roster: controller.players,
                                playerId: entry.playerId ?? '',
                                size: 30,
                              ),
                              const SizedBox(width: 8),
                              Flexible(child: bubble),
                            ],
                          );
                        },
                      ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('online-chat-input'),
                      controller: _inputController,
                      maxLength: maxChatLength,
                      maxLengthEnforcement: MaxLengthEnforcement.enforced,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _send(),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: p.cardInk,
                      ),
                      cursorColor: p.accent,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'Escribí un mensaje…',
                        hintMaxLines: 2,
                        hintStyle: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: p.cardInk.withValues(alpha: 0.5),
                        ),
                        filled: true,
                        fillColor: p.card,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: p.accent, width: 2),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  PillButton(
                    label: 'Enviar',
                    height: 46,
                    onPressed: trimmed.isEmpty ? null : _send,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
