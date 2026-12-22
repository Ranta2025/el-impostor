import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../theme/palettes.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online_room_shell.dart';

class OnlineHomeScreen extends StatefulWidget {
  const OnlineHomeScreen({super.key});

  @override
  State<OnlineHomeScreen> createState() => _OnlineHomeScreenState();
}

class _OnlineHomeScreenState extends State<OnlineHomeScreen> {
  OnlineController? _fallback;
  OnlineController? _bound;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  String _code = '';

  OnlineController get _controller =>
      ImpostorScope.of(context).onlineController ??
      (_fallback ??= OnlineController());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = _controller;
    if (!identical(_bound, controller)) {
      _bound?.removeListener(_onControllerChanged);
      _bound = controller;
      controller.addListener(_onControllerChanged);
      unawaited(controller.initialize());
      _syncName();
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    void update() {
      if (!mounted) return;
      _syncName();
      setState(() {});
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => update());
    } else {
      update();
    }
  }

  void _syncName() {
    final name = _controller.name;
    if (_nameController.text != name) {
      _nameController.value = TextEditingValue(
        text: name,
        selection: TextSelection.collapsed(offset: name.length),
      );
    }
  }

  @override
  void dispose() {
    _bound?.removeListener(_onControllerChanged);
    _nameController.dispose();
    _codeController.dispose();
    _fallback?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = _controller;
    if (controller.playerId != null) {
      return OnlineRoomShell(controller: controller);
    }
    final connecting =
        controller.connection == OnlineConnectionStatus.connecting ||
        controller.connection == OnlineConnectionStatus.reconnecting;
    final trimmedName = controller.name.trim();
    final cleanCode = _code.trim().toUpperCase();
    final canCreate = trimmedName.isNotEmpty && !controller.busy && !connecting;
    final canJoin =
        trimmedName.isNotEmpty &&
        onlineRoomCodePattern.hasMatch(cleanCode) &&
        !controller.busy &&
        !connecting;
    final saved = controller.savedSession;

    return Scaffold(
      backgroundColor: p.background,
      body: AuroraBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        GlassIconButton(
                          icon: Icon(
                            Icons.arrow_back,
                            size: 18,
                            color: p.foreground,
                          ),
                          tooltip: 'Volver',
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'El Impostor',
                            style: TextStyle(
                              fontFamily: 'Archivo Black',
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.2,
                              color: p.foreground,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Short screens keep both ways in above the fold.
                    if (MediaQuery.sizeOf(context).height >= 620) ...[
                      Center(
                        child: SuspectAvatar(
                          suspect: Suspect.gota,
                          expression: Expression.happy,
                          size: (MediaQuery.sizeOf(context).height * 0.11)
                              .clamp(64, 96),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      'Jugar online',
                      textAlign: TextAlign.center,
                      style: titleStyle(p, size: 34),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Jugá con amigos en sus teléfonos. Creá una sala o unite con un código.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                        color: p.soft,
                      ),
                    ),
                    if (controller.error != null) ...[
                      const SizedBox(height: 14),
                      _OnlineErrorBanner(
                        message: controller.error!.message,
                        onDismiss: controller.clearError,
                      ),
                    ],
                    if (saved != null) ...[
                      const SizedBox(height: 14),
                      GlassPanel(
                        borderRadius: 22,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('SESIÓN GUARDADA', style: kickerStyle(p)),
                            const SizedBox(height: 6),
                            Text(
                              'Sala ${saved.code} · ${saved.name}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: p.soft,
                              ),
                            ),
                            const SizedBox(height: 10),
                            PillButton(
                              label: 'Volver a la sala ${saved.code}',
                              ghost: true,
                              height: 48,
                              expand: true,
                              onPressed: connecting
                                  ? null
                                  : () => unawaited(controller.rejoinSaved()),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    GlassPanel(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('TU NOMBRE', style: kickerStyle(p)),
                          const SizedBox(height: 8),
                          TextField(
                            key: const ValueKey('online-name'),
                            controller: _nameController,
                            maxLength: maxOnlineNameLength,
                            maxLengthEnforcement: MaxLengthEnforcement.enforced,
                            textCapitalization: TextCapitalization.words,
                            onChanged: (value) {
                              unawaited(controller.setName(value));
                            },
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: p.cardInk,
                            ),
                            cursorColor: p.accent,
                            decoration: _fieldDecoration(p, 'Tu nombre'),
                          ),
                          const SizedBox(height: 6),
                          PillButton(
                            label: controller.busy ? 'Creando…' : 'Crear sala',
                            expand: true,
                            onPressed: canCreate
                                ? () => unawaited(controller.createAndJoin())
                                : null,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: Container(height: 1.5, color: p.edge)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'o',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: p.dim,
                            ),
                          ),
                        ),
                        Expanded(child: Container(height: 1.5, color: p.edge)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    GlassPanel(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('CÓDIGO DE SALA', style: kickerStyle(p)),
                          const SizedBox(height: 8),
                          TextField(
                            key: const ValueKey('online-code'),
                            controller: _codeController,
                            maxLength: roomCodeLength,
                            maxLengthEnforcement: MaxLengthEnforcement.enforced,
                            textCapitalization: TextCapitalization.characters,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp('[A-Za-z0-9]'),
                              ),
                            ],
                            onChanged: (value) {
                              final upper = value.toUpperCase();
                              if (upper != _codeController.text) {
                                _codeController.value = TextEditingValue(
                                  text: upper,
                                  selection: TextSelection.collapsed(
                                    offset: upper.length,
                                  ),
                                );
                              }
                              setState(() => _code = upper);
                            },
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2,
                              color: p.cardInk,
                            ),
                            cursorColor: p.accent,
                            decoration: _fieldDecoration(p, 'ABC234'),
                          ),
                          const SizedBox(height: 6),
                          PillButton(
                            label: 'Unirme con código',
                            ghost: true,
                            expand: true,
                            onPressed: canJoin
                                ? () => unawaited(
                                    controller.joinWithCode(cleanCode),
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                    if (connecting) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Conectando…',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: p.soft,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      'Solo necesitás internet para jugar online.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.soft,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GlassPanel(
                      borderRadius: 16,
                      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                      child: Row(
                        children: [
                          Icon(Icons.public, size: 18, color: p.accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('DESDE LA WEB', style: kickerStyle(p)),
                                Text(
                                  onlineWebHost,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    color: p.foreground,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await Clipboard.setData(
                                const ClipboardData(text: onlineWebUrl),
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Enlace copiado'),
                                  ),
                                );
                              }
                            },
                            child: Text(
                              'Copiar',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: p.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(ImpostorPalette p, String hint) =>
      InputDecoration(
        counterText: '',
        hintText: hint,
        hintStyle: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: p.cardInk.withValues(alpha: 0.5),
        ),
        filled: true,
        fillColor: p.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.accent, width: 2),
        ),
      );
}

class _OnlineErrorBanner extends StatelessWidget {
  const _OnlineErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: p.danger.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.danger, width: 1.5),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.3,
                fontWeight: FontWeight.w800,
                color: p.foreground,
              ),
            ),
          ),
          TextButton(
            onPressed: onDismiss,
            child: Text(
              'Cerrar',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: p.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
