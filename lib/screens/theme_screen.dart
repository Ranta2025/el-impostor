import 'package:material_ui/material_ui.dart';

import '../content/changelog.dart';
import '../feedback/feedback.dart';
import '../screens/changelog_screen.dart';
import '../screens/feedback_screen.dart';
import '../theme/palettes.dart';
import '../ui/aurora_background.dart';
import '../update/updater.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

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
                        Text('Tema', style: titleStyle(p, size: 26)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _ThemePreview(palette: p),
                    const SizedBox(height: 14),
                    Text('TEMAS', style: kickerStyle(p)),
                    const SizedBox(height: 8),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: ImpostorPalette.all.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisExtent: 116,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemBuilder: (context, index) {
                        final tile = ImpostorPalette.all[index];
                        return _ThemeTile(
                          palette: tile,
                          selected: tile.id == p.id,
                          onTap: () => scope.setThemeId(tile.id),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => scope.setAnimations(!scope.animations),
                      child: GlassPanel(
                        borderRadius: 20,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Animaciones',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: p.foreground,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Volteos, brillos y confeti',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: p.dim,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ToggleSwitch(
                              value: scope.animations,
                              onChanged: scope.setAnimations,
                              semanticLabel: 'Animaciones',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text('NOVEDADES', style: kickerStyle(p)),
                    const SizedBox(height: 8),
                    _ChangelogPanel(updater: scope.updater),
                    const SizedBox(height: 18),
                    Text('ACTUALIZACIONES', style: kickerStyle(p)),
                    const SizedBox(height: 8),
                    _UpdatesPanel(updater: scope.updater),
                    const SizedBox(height: 18),
                    Text('AYUDA', style: kickerStyle(p)),
                    const SizedBox(height: 8),
                    const _FeedbackPanel(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.palette});

  final ImpostorPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return GlassPanel(
      borderRadius: 26,
      padding: const EdgeInsets.all(12),
      semanticLabel: 'Vista previa del tema ${p.name}',
      child: Row(
        children: [
          SizedBox(
            width: 78,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.rotate(
                  angle: -0.22,
                  child: Container(
                    width: 38,
                    height: 52,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
                      color: p.aurora[0],
                      border: Border.all(color: p.cardInk, width: 2),
                    ),
                  ),
                ),
                Transform.rotate(
                  angle: -0.06,
                  child: HoloFrame(
                    borderRadius: 11,
                    borderWidth: 2,
                    child: SizedBox(
                      width: 38,
                      height: 52,
                      child: Center(
                        child: Text(
                          '?',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: p.cardInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Transform.rotate(
                  angle: 0.18,
                  child: HoloFrame(
                    borderRadius: 11,
                    borderWidth: 2,
                    child: SizedBox(
                      width: 38,
                      height: 52,
                      child: Center(
                        child: Text(
                          '!',
                          style: TextStyle(
                            fontFamily: 'Archivo Black',
                            fontSize: 22,
                            color: p.cardInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                    color: ImpostorScope.of(context).palette.foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Así se ven las cartas y los botones.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ImpostorScope.of(context).palette.soft,
                  ),
                ),
                const SizedBox(height: 7),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: ImpostorScope.of(context).palette.accent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '¡A jugar!',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: ImpostorScope.of(context).palette.onAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final ImpostorPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = BorderRadius.circular(20);
    return Semantics(
      button: true,
      selected: selected,
      label: '${p.name} · ${p.tagline}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: selected ? p.accent : p.edge,
              width: selected ? 3 : 1.5,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: p.accent.withValues(alpha: 0.3),
                      blurRadius: 0,
                      spreadRadius: 4,
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: p.background)),
                Positioned(
                  right: -30,
                  top: -40,
                  width: 130,
                  height: 130,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.aurora[0].withValues(alpha: 0.5),
                    ),
                  ),
                ),
                Positioned(
                  left: -30,
                  bottom: -50,
                  width: 130,
                  height: 130,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.aurora[2].withValues(alpha: 0.4),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: p.foreground,
                        ),
                      ),
                      Text(
                        p.tagline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: p.soft,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            width: 30,
                            height: 40,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: p.aurora[1],
                              border: Border.all(color: p.cardInk, width: 2),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: p.card,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Center(
                                child: Text(
                                  '?',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: p.cardInk,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.accent,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: p.cardInk,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                'Jugar',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: p.onAccent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Positioned(
                    right: 9,
                    top: 9,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: p.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.check, size: 15, color: p.onAccent),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Installed version's release notes plus the full changelog (S26).
class _ChangelogPanel extends StatefulWidget {
  const _ChangelogPanel({required this.updater});

  final Updater updater;

  @override
  State<_ChangelogPanel> createState() => _ChangelogPanelState();
}

class _ChangelogPanelState extends State<_ChangelogPanel> {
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
    final p = ImpostorScope.of(context).palette;
    final newest = releaseNotes.first;
    final installed = _installedName == null
        ? null
        : releaseNoteFor(_installedName!);
    final note = installed ?? newest;
    final fallback = _loaded && installed == null;
    return GlassPanel(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fallback) ...[
            Text(
              'Lo último:',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: p.accent,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            note.title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: p.foreground,
            ),
          ),
          const SizedBox(height: 8),
          for (final bullet in note.bullets)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '•',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: p.accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      bullet,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: p.soft,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          PillButton(
            label: 'Ver todas las novedades',
            ghost: true,
            expand: true,
            height: 44,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ChangelogScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

/// Installed version plus the GitHub update check (S14).
class _UpdatesPanel extends StatefulWidget {
  const _UpdatesPanel({required this.updater});

  final Updater updater;

  @override
  State<_UpdatesPanel> createState() => _UpdatesPanelState();
}

class _UpdatesPanelState extends State<_UpdatesPanel> {
  AppVersion? _installed;
  UpdateInfo? _available;
  String? _message;
  bool _busy = false;
  bool _checking = false;
  double? _progress;

  @override
  void initState() {
    super.initState();
    widget.updater.currentVersion().then(
      (v) {
        if (mounted) setState(() => _installed = v);
      },
      onError: (Object _) {
        if (mounted) {
          setState(() => _message = 'No se pudo leer la versión instalada.');
        }
      },
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on UpdateException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'Algo salió mal. Probá de nuevo.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _checking = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _check() => _run(() async {
    setState(() => _checking = true);
    final latest = await widget.updater.fetchLatest();
    final installed = _installed ?? await widget.updater.currentVersion();
    if (!mounted) return;
    setState(() {
      _installed = installed;
      _available = latest.isNewerThan(installed) ? latest : null;
      _message = _available == null ? 'Ya tenés la última versión.' : null;
    });
  });

  Future<void> _install() => _run(() async {
    final started = await widget.updater.downloadAndInstall(
      _available!,
      onProgress: (value) {
        if (mounted) setState(() => _progress = value);
      },
    );
    if (!mounted) return;
    setState(() {
      _message = started ? 'Abriendo el instalador…' : 'Permití "Instalar apps desconocidas" para El Impostor y tocá de nuevo Descargar e instalar.';
    });
  });

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final available = _available;
    final progress = _progress;
    return GlassPanel(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _installed == null ? 'Versión…' : 'Versión ${_installed!.name}',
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
          if (_message != null) ...[
            const SizedBox(height: 8),
            Text(
              _message!,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.soft,
              ),
            ),
          ],
          if (_checking) ...[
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
          if (progress != null || _checking) ...[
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
            label: _checking
                ? 'Buscando…'
                : available == null
                ? 'Buscar actualizaciones'
                : 'Descargar e instalar',
            ghost: available == null,
            expand: true,
            height: 50,
            onPressed: _busy ? null : (available == null ? _check : _install),
          ),
        ],
      ),
    );
  }
}

/// Opens the feedback form for a bug report or an idea (S23).
class _FeedbackPanel extends StatelessWidget {
  const _FeedbackPanel();

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return GlassPanel(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '¿Un error o una idea?',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: p.foreground,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Escribí lo que pasó o tu idea en un formulario. Se publica como issue en GitHub, sin cuenta.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: p.soft,
            ),
          ),
          const SizedBox(height: 12),
          PillButton(
            label: 'Reportar un error',
            ghost: true,
            expand: true,
            height: 44,
            onPressed: () => _open(context, FeedbackKind.bug),
          ),
          const SizedBox(height: 8),
          PillButton(
            label: 'Sugerir una mejora',
            expand: true,
            height: 44,
            onPressed: () => _open(context, FeedbackKind.improvement),
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, FeedbackKind kind) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => FeedbackScreen(kind: kind)));
  }
}
