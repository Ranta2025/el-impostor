import 'package:material_ui/material_ui.dart';

import '../content/changelog.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

/// Every bundled release's notes, newest first (S26).
class ChangelogScreen extends StatelessWidget {
  const ChangelogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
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
                        Text('Novedades', style: titleStyle(p, size: 26)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    for (final note in releaseNotes) ...[
                      _ReleaseCard(note: note),
                      const SizedBox(height: 12),
                    ],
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

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({required this.note});

  final ReleaseNote note;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final date = note.date;
    return GlassPanel(
      borderRadius: 22,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Versión ${note.version}', style: kickerStyle(p)),
          const SizedBox(height: 6),
          Text(note.title, style: titleStyle(p, size: 22)),
          if (date != null) ...[
            const SizedBox(height: 4),
            Text(
              date,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.dim,
              ),
            ),
          ],
          const SizedBox(height: 10),
          for (final bullet in note.bullets)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '•',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: p.accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      bullet,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: p.soft,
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
