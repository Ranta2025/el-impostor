import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../feedback/feedback.dart';
import '../theme/palettes.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

/// Form where the player writes a bug report or an idea; on send the relay
/// publishes it as a GitHub issue (S23).
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key, required this.kind});

  final FeedbackKind kind;

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _main = TextEditingController();
  final _extra = TextEditingController();
  bool _sending = false;
  String? _error;
  FeedbackReceipt? _receipt;

  bool get _isBug => widget.kind == FeedbackKind.bug;

  @override
  void dispose() {
    _main.dispose();
    _extra.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final main = _main.text.trim();
    if (main.length < 5) {
      setState(() {
        _error = _isBug
            ? 'Contá un poco más qué pasó.'
            : 'Contá un poco más tu idea.';
      });
      return;
    }
    FocusScope.of(context).unfocus();
    final scope = ImpostorScope.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final version = await scope.updater.currentVersion();
      final receipt = await scope.feedback.submit(
        FeedbackReport(
          kind: widget.kind,
          message: main,
          extra: _extra.text.trim(),
          version: version,
        ),
      );
      if (!mounted) return;
      setState(() => _receipt = receipt);
    } on FeedbackException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No se pudo enviar el reporte. Probá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  InputDecoration _decoration(ImpostorPalette p, String hint) =>
      InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontSize: 14,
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

  TextStyle _fieldStyle(ImpostorPalette p) => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    height: 1.35,
    color: p.cardInk,
  );

  @override
  Widget build(BuildContext context) {
    final scope = ImpostorScope.of(context);
    final p = scope.palette;
    final receipt = _receipt;
    return Scaffold(
      backgroundColor: p.background,
      body: AuroraBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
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
                          onTap: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _isBug ? 'Reportar un error' : 'Sugerir una mejora',
                            style: titleStyle(p, size: 24),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (receipt != null)
                      ..._success(p, receipt)
                    else
                      ..._form(p),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _success(ImpostorPalette p, FeedbackReceipt receipt) => [
    GlassPanel(
      borderRadius: 24,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.check_circle, size: 48, color: p.accent),
          const SizedBox(height: 10),
          Text('¡Gracias!', style: titleStyle(p, size: 24)),
          const SizedBox(height: 6),
          Text(
            '${_isBug ? 'Tu reporte quedó' : 'Tu sugerencia quedó'} como issue #${receipt.number} en GitHub.',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
          const SizedBox(height: 16),
          PillButton(
            label: 'Volver a Ajustes',
            expand: true,
            height: 50,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _form(ImpostorPalette p) => [
    Text(
      _isBug
          ? 'Contá qué pasaba cuando falló. Se envía como issue a GitHub con tu versión y tu equipo.'
          : 'Contá qué te gustaría mejorar. Se envía como issue a GitHub con tu versión y tu equipo.',
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: p.soft,
      ),
    ),
    const SizedBox(height: 16),
    Text(
      _isBug ? '¿QUÉ PASÓ?' : '¿QUÉ TE GUSTARÍA MEJORAR?',
      style: kickerStyle(p),
    ),
    const SizedBox(height: 8),
    TextField(
      key: const ValueKey('feedback-main'),
      controller: _main,
      enabled: !_sending,
      minLines: 4,
      maxLines: 8,
      maxLength: 1500,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      style: _fieldStyle(p),
      cursorColor: p.accent,
      decoration: _decoration(
        p,
        _isBug ? 'Contá qué hacías y qué salió mal.' : 'Contá tu idea.',
      ),
    ),
    const SizedBox(height: 10),
    Text(
      _isBug
          ? '¿QUÉ ESPERABAS QUE PASARA? (OPCIONAL)'
          : '¿POR QUÉ TE SERVIRÍA? (OPCIONAL)',
      style: kickerStyle(p),
    ),
    const SizedBox(height: 8),
    TextField(
      key: const ValueKey('feedback-extra'),
      controller: _extra,
      enabled: !_sending,
      minLines: 2,
      maxLines: 5,
      maxLength: 600,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      style: _fieldStyle(p),
      cursorColor: p.accent,
      decoration: _decoration(
        p,
        _isBug
            ? 'Contá qué esperabas que pasara.'
            : 'Contá por qué te serviría.',
      ),
    ),
    if (_error != null) ...[
      const SizedBox(height: 4),
      Text(
        _error!,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: p.accent,
        ),
      ),
    ],
    const SizedBox(height: 12),
    if (_sending) ...[
      ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          minHeight: 6,
          color: p.accent,
          backgroundColor: p.foreground.withValues(alpha: 0.15),
        ),
      ),
      const SizedBox(height: 10),
    ],
    PillButton(
      label: _sending
          ? 'Enviando…'
          : (_isBug ? 'Enviar reporte' : 'Enviar sugerencia'),
      expand: true,
      height: 52,
      onPressed: _sending ? null : _submit,
    ),
  ];
}
