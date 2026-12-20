import 'package:material_ui/material_ui.dart';

import '../content/changelog.dart';
import '../feedback/feedback.dart';
import '../screens/changelog_screen.dart';
import '../screens/feedback_screen.dart';
import '../screens/help_sheet.dart';
import '../screens/theme_picker_screen.dart';
import '../theme/palettes.dart';
import '../update/update_controller.dart';
import '../update/updater.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

/// Settings list grouped into Apariencia, App and Ayuda (S35).
class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = ImpostorScope.of(context);
    final p = scope.palette;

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
                        Text('Ajustes', style: titleStyle(p, size: 26)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text('APARIENCIA', style: kickerStyle(p)),
                    const SizedBox(height: 8),
                    GlassPanel(
                      borderRadius: 20,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          SettingsRow(
                            title: 'Tema',
                            subtitle: p.name,
                            trailing: _ThemeDots(palette: p),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const ThemePickerScreen(),
                              ),
                            ),
                          ),
                          const _SettingsDivider(),
                          SettingsRow(
                            title: 'Animaciones',
                            subtitle: 'Volteos, brillos y confeti',
                            chevron: false,
                            toggled: scope.animations,
                            trailing: ToggleSwitch(
                              value: scope.animations,
                              onChanged: scope.setAnimations,
                            ),
                            onTap: () => scope.setAnimations(!scope.animations),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text('APP', style: kickerStyle(p)),
                    const SizedBox(height: 8),
                    _UpdatesPanel(controller: scope.updateController),
                    const SizedBox(height: 8),
                    GlassPanel(
                      borderRadius: 20,
                      padding: EdgeInsets.zero,
                      child: _ChangelogRow(updater: scope.updater),
                    ),
                    const SizedBox(height: 18),
                    Text('AYUDA', style: kickerStyle(p)),
                    const SizedBox(height: 8),
                    GlassPanel(
                      borderRadius: 20,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          SettingsRow(
                            title: 'Cómo se juega',
                            onTap: () => showHelpSheet(context),
                          ),
                          const _SettingsDivider(),
                          SettingsRow(
                            title: 'Reportar un error',
                            onTap: () =>
                                _openFeedback(context, FeedbackKind.bug),
                          ),
                          const _SettingsDivider(),
                          SettingsRow(
                            title: 'Sugerir una mejora',
                            onTap: () => _openFeedback(
                              context,
                              FeedbackKind.improvement,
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

  void _openFeedback(BuildContext context, FeedbackKind kind) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => FeedbackScreen(kind: kind)));
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      height: 1,
      margin: const EdgeInsets.only(left: 14),
      color: p.edge.withValues(alpha: 0.5),
    );
  }
}

/// Background, accent and card swatches of the current theme (S35).
class _ThemeDots extends StatelessWidget {
  const _ThemeDots({required this.palette});

  final ImpostorPalette palette;

  @override
  Widget build(BuildContext context) {
    final colors = [palette.background, palette.accent, palette.card];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < colors.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Container(
            key: ValueKey('theme-dot-$i'),
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: colors[i],
              shape: BoxShape.circle,
              border: Border.all(color: palette.cardInk, width: 1.5),
            ),
          ),
        ],
      ],
    );
  }
}

/// Row that opens the full changelog, with the installed release's name as
/// subtitle or the newest release when the installed one has no entry (S26).
class _ChangelogRow extends StatefulWidget {
  const _ChangelogRow({required this.updater});

  final Updater updater;

  @override
  State<_ChangelogRow> createState() => _ChangelogRowState();
}

class _ChangelogRowState extends State<_ChangelogRow> {
  String? _installedName;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    widget.updater.currentVersion().then(
      (v) {
        if (mounted) {
          setState(() {
            _installedName = v.name;
            _loaded = true;
          });
        }
      },
      onError: (Object _) {
        if (mounted) setState(() => _loaded = true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final newest = releaseNotes.first;
    final installed = _installedName == null
        ? null
        : releaseNoteFor(_installedName!);
    final note = installed ?? newest;
    final fallback = _loaded && installed == null;
    final subtitle = fallback
        ? 'Lo último: ${newest.version}'
        : 'Qué trae la ${note.version}';
    return SettingsRow(
      title: 'Novedades',
      subtitle: subtitle,
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const ChangelogScreen())),
    );
  }
}

/// Installed version plus the GitHub update check, backed by app state
/// (S14, S22, S27).
class _UpdatesPanel extends StatelessWidget {
  const _UpdatesPanel({required this.controller});

  final UpdateController controller;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final installed = controller.installed;
        final available = controller.available;
        final message = controller.message;
        final checking = controller.checking;
        final downloading = controller.downloading;
        final progress = controller.progress;
        final busy = checking || downloading;
        final percent = progress != null && progress >= 0
            ? (progress * 100).round()
            : null;
        final label = checking
            ? 'Buscando…'
            : downloading
            ? (percent == null ? 'Descargando…' : 'Descargando… $percent%')
            : available == null
            ? 'Buscar actualizaciones'
            : 'Descargar e instalar';
        return GlassPanel(
          borderRadius: 20,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                installed == null ? 'Versión…' : 'Versión ${installed.name}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: p.foreground,
                ),
              ),
              if (available != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Hay una versión nueva: ${available.versionName}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: p.accent,
                  ),
                ),
                if (available.notes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    available.notes,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.soft,
                    ),
                  ),
                ],
              ],
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: p.soft,
                  ),
                ),
              ],
              if (checking) ...[
                const SizedBox(height: 8),
                Text(
                  'Buscando actualizaciones…',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: p.soft,
                  ),
                ),
              ],
              if (progress != null || checking || downloading) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: progress == null || progress < 0 ? null : progress,
                    minHeight: 6,
                    color: p.accent,
                    backgroundColor: p.foreground.withValues(alpha: 0.15),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              PillButton(
                label: label,
                ghost: available == null,
                expand: true,
                height: 50,
                onPressed: busy
                    ? null
                    : (available == null
                          ? controller.check
                          : controller.install),
              ),
            ],
          ),
        );
      },
    );
  }
}
