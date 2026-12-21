import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../theme/palettes.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online_common.dart';

const List<OnlineGameMode> _onlineModes = [
  OnlineGameMode.classic,
  OnlineGameMode.incognito,
  OnlineGameMode.chaos,
  OnlineGameMode.dosPalabras,
  OnlineGameMode.camaleon,
  OnlineGameMode.preguntas,
  OnlineGameMode.infiltrado,
  OnlineGameMode.dibujo,
];

IconData _modeIcon(OnlineGameMode mode) => switch (mode) {
  OnlineGameMode.classic => Icons.theater_comedy,
  OnlineGameMode.incognito => Icons.visibility_off,
  OnlineGameMode.chaos => Icons.casino,
  OnlineGameMode.dosPalabras => Icons.text_fields,
  OnlineGameMode.camaleon => Icons.grid_view,
  OnlineGameMode.preguntas => Icons.question_answer,
  OnlineGameMode.infiltrado => Icons.psychology,
  OnlineGameMode.dibujo => Icons.brush,
};

String _minPlayersNotice(OnlineGameMode mode) => switch (mode) {
  OnlineGameMode.infiltrado => 'Infiltrado necesita al menos 4 jugadores',
  OnlineGameMode.dibujo => 'Dibujo necesita al menos 4 jugadores',
  _ => 'Se necesitan al menos 3 jugadores para empezar',
};

class OnlineLobbyScreen extends StatefulWidget {
  const OnlineLobbyScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineLobbyScreen> createState() => _OnlineLobbyScreenState();
}

class _OnlineLobbyScreenState extends State<OnlineLobbyScreen> {
  RoomSettings? _draft;
  RoomSettings? _serverSettings;
  String? _copyStatus;

  OnlineController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _serverSettings = _controller.settings;
    _draft = _serverSettings;
    _controller.addListener(_onControllerChanged);
    unawaited(Future<void>.microtask(_controller.loadCategories));
  }

  @override
  void didUpdateWidget(covariant OnlineLobbyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _serverSettings = widget.controller.settings;
      _draft = _serverSettings;
      unawaited(Future<void>.microtask(widget.controller.loadCategories));
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  int _effectiveMaxImpostors(RoomSettings settings) {
    final computed = maxOnlineImpostorsFor(
      _controller.players.length,
      mrWhite: settings.mrWhite,
    );
    return computed < 1 ? 1 : computed;
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final server = _controller.settings;
    if (server != null && server != _serverSettings) {
      _serverSettings = server;
      _draft = server;
    }
    if (server != null &&
        _controller.isHost &&
        server.mode != OnlineGameMode.infiltrado) {
      final maxImpostors = _effectiveMaxImpostors(server);
      if (server.impostors > maxImpostors) {
        final clamped = server.copyWith(impostors: maxImpostors);
        _draft = clamped;
        _controller.sendSettings(clamped);
      }
    }
    setState(() {});
  }

  RoomSettings? get _settings => _draft ?? _controller.settings;

  void _update(RoomSettings next) {
    var categories = next.categories;
    if (next.mode == OnlineGameMode.preguntas) {
      categories = const [];
    } else {
      if (categories.isEmpty) {
        final known = _controller.categories;
        if (known != null && known.isNotEmpty) {
          final valid = next.mode == OnlineGameMode.camaleon
              ? known
                    .where(
                      (category) =>
                          category.wordCount >= onlineCamaleonGridSize,
                    )
                    .toList()
              : known;
          if (valid.isNotEmpty) {
            categories = [valid.first.id];
          }
        }
      }
      if (next.mode == OnlineGameMode.camaleon) {
        final known = _controller.categories;
        if (known != null && known.isNotEmpty) {
          final validIds = {
            for (final category in known)
              if (category.wordCount >= onlineCamaleonGridSize) category.id,
          };
          final filtered = categories
              .where(validIds.contains)
              .toList(growable: false);
          if (filtered.isNotEmpty) {
            categories = filtered;
          } else if (validIds.isNotEmpty) {
            categories = [
              known
                  .firstWhere((category) => validIds.contains(category.id))
                  .id,
            ];
          }
        }
      }
    }
    final normalized = next.copyWith(categories: categories);
    final maxImpostors = _effectiveMaxImpostors(normalized);
    final settings = normalized.mode == OnlineGameMode.infiltrado
        ? normalized.copyWith(
            rounds: normalized.rounds.clamp(
              minOnlineRounds,
              maxOnlineRounds,
            ),
          )
        : normalized.copyWith(
            impostors: normalized.impostors.clamp(1, maxImpostors),
            rounds: normalized.rounds.clamp(minOnlineRounds, maxOnlineRounds),
          );
    setState(() => _draft = settings);
    _controller.sendSettings(settings);
  }

  Future<void> _copyCode() async {
    final code = _controller.code ?? '';
    try {
      await Clipboard.setData(ClipboardData(text: code));
      if (!mounted) return;
      setState(() => _copyStatus = 'Código copiado');
    } catch (_) {
      if (!mounted) return;
      setState(() => _copyStatus = 'No se pudo copiar');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = _controller;
    final players = controller.players;
    final lobby = controller.lobby;
    final isHost = controller.isHost;
    final settings = _settings;
    final maxImpostors = settings == null
        ? 1
        : _effectiveMaxImpostors(settings);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassPanel(
            borderRadius: 24,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('CÓDIGO DE SALA', style: kickerStyle(p)),
                const SizedBox(height: 4),
                Text(
                  controller.code ?? '',
                  textAlign: TextAlign.center,
                  style: titleStyle(p, size: 42).copyWith(letterSpacing: 4),
                ),
                const SizedBox(height: 4),
                Text(
                  'Compartí el código con tus amigos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.soft,
                  ),
                ),
                const SizedBox(height: 10),
                PillButton(
                  label: 'Copiar código',
                  ghost: true,
                  height: 46,
                  expand: true,
                  onPressed: _copyCode,
                ),
                if (_copyStatus != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _copyStatus!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: p.accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OnlineSectionHead(
                  kicker: 'JUGADORES · ${players.length}',
                  trailing: lobby.isFull ? const OnlineTag('Sala llena') : null,
                ),
                const SizedBox(height: 10),
                for (final player in players)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        OnlineAvatar(name: player.name, size: 36),
                        const SizedBox(width: 10),
                        OnlineConnectionDot(connected: player.connected),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            player.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: p.foreground,
                            ),
                          ),
                        ),
                        if (controller.voiceStatusFor(player.id)
                            case final voiceStatus?) ...[
                          const SizedBox(width: 6),
                          OnlineTag(
                            voiceStatus,
                            highlight: voiceStatus == 'con voz',
                          ),
                        ],
                        if (player.id == controller.playerId) ...[
                          const SizedBox(width: 6),
                          const OnlineTag('vos', highlight: true),
                        ],
                        if (player.id == controller.hostId) ...[
                          const SizedBox(width: 6),
                          const OnlineHostCrown(),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OnlineSectionHead(
                  kicker: 'AJUSTES',
                  trailing: isHost
                      ? null
                      : const OnlineTag('Solo el anfitrión'),
                ),
                const SizedBox(height: 10),
                if (settings == null)
                  Text(
                    'Cargando ajustes…',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: p.soft,
                    ),
                  )
                else if (isHost)
                  _HostSettings(
                    settings: settings,
                    playersCount: players.length,
                    maxImpostors: maxImpostors,
                    controller: controller,
                    onUpdate: _update,
                  )
                else
                  _GuestSettings(
                    settings: settings,
                    playersCount: players.length,
                    controller: controller,
                  ),
              ],
            ),
          ),
          if (isHost && settings != null) ...[
            const SizedBox(height: 12),
            if (players.length < minOnlinePlayersForMode(settings.mode))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _minPlayersNotice(settings.mode),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: p.accent,
                  ),
                ),
              ),
            PillButton(
              label: 'Empezar',
              expand: true,
              onPressed:
                  controller.canStart &&
                      players.length >=
                          minOnlinePlayersForMode(settings.mode)
                  ? controller.startGame
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _HostSettings extends StatelessWidget {
  const _HostSettings({
    required this.settings,
    required this.playersCount,
    required this.maxImpostors,
    required this.controller,
    required this.onUpdate,
  });

  final RoomSettings settings;
  final int playersCount;
  final int maxImpostors;
  final OnlineController controller;
  final ValueChanged<RoomSettings> onUpdate;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final categoryInfo = controller.categories;
    final impostors = settings.impostors.clamp(1, maxImpostors);
    final preguntas = settings.mode == OnlineGameMode.preguntas;
    final infiltrado = settings.mode == OnlineGameMode.infiltrado;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Modo', style: _labelStyle(p)),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final tileWidth = (constraints.maxWidth - 12) / 3;
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final mode in _onlineModes)
                  SizedBox(
                    width: tileWidth,
                    child: _ModeOption(
                      mode: mode,
                      selected: settings.mode == mode,
                      onTap: () => onUpdate(settings.copyWith(mode: mode)),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 4),
        Text(
          settings.mode.description,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.25,
            fontWeight: FontWeight.w600,
            color: p.soft,
          ),
        ),
        if (!preguntas) ...[
          const SizedBox(height: 14),
          Text('Categorías', style: _labelStyle(p)),
          const SizedBox(height: 6),
          if (controller.loadingCategories)
            Text(
              'Cargando categorías…',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.soft,
              ),
            )
          else if (controller.categoriesError != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  controller.categoriesError!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: p.danger,
                  ),
                ),
                const SizedBox(height: 6),
                PillButton(
                  label: 'Reintentar',
                  ghost: true,
                  height: 42,
                  onPressed: () =>
                      unawaited(controller.loadCategories(force: true)),
                ),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in categoryInfo ?? const <CategoryInfo>[])
                  _CategoryChip(
                    category: category,
                    selected: settings.categories.contains(category.id),
                    onlyOne:
                        settings.categories.contains(category.id) &&
                        settings.categories.length <= 1,
                    disabled:
                        settings.mode == OnlineGameMode.camaleon &&
                        category.wordCount < onlineCamaleonGridSize,
                    onTap: () {
                      final selected = settings.categories.contains(
                        category.id,
                      );
                      if (selected && settings.categories.length <= 1) return;
                      final next = selected
                          ? settings.categories
                                .where((id) => id != category.id)
                                .toList()
                          : [...settings.categories, category.id];
                      onUpdate(settings.copyWith(categories: next));
                    },
                  ),
              ],
            ),
        ],
        const SizedBox(height: 16),
        Opacity(
          opacity: infiltrado ? 0.5 : 1,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('IMPOSTORES', style: kickerStyle(p)),
                    const SizedBox(height: 2),
                    Text(
                      infiltrado
                          ? 'No aplica en Infiltrado'
                          : '1 a $maxImpostors con $playersCount '
                                '${playersCount == 1 ? 'jugador' : 'jugadores'}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: infiltrado ? p.dim : p.soft,
                      ),
                    ),
                  ],
                ),
              ),
              GlassIconButton(
                icon: Icon(Icons.remove, size: 18, color: p.foreground),
                tooltip: 'Menos impostores',
                onTap: !infiltrado && impostors > 1
                    ? () => onUpdate(
                        settings.copyWith(impostors: impostors - 1),
                      )
                    : null,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '$impostors',
                  key: const ValueKey('online-impostors-count'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: infiltrado ? p.dim : p.foreground,
                  ),
                ),
              ),
              GlassIconButton(
                icon: Icon(Icons.add, size: 18, color: p.foreground),
                tooltip: 'Más impostores',
                onTap: !infiltrado && impostors < maxImpostors
                    ? () => onUpdate(
                        settings.copyWith(impostors: impostors + 1),
                      )
                    : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _HintSettingRow(settings: settings, onUpdate: onUpdate),
        const SizedBox(height: 8),
        _RoleSettingRow(
          label: 'Mr. White',
          subtitle: 'Sin palabra: gana solo si adivina',
          lockedText: 'Mr. White necesita al menos 5 jugadores',
          value: settings.mrWhite,
          locked: playersCount < onlineMinRolePlayers,
          modeDisabled: infiltrado,
          onChanged: (value) => onUpdate(settings.copyWith(mrWhite: value)),
        ),
        const SizedBox(height: 6),
        _RoleSettingRow(
          label: 'Bufón',
          subtitle: 'Gana si lo votan',
          lockedText: 'Bufón necesita al menos 5 jugadores',
          value: settings.bufon,
          locked: playersCount < onlineMinRolePlayers,
          modeDisabled: infiltrado,
          onChanged: (value) => onUpdate(settings.copyWith(bufon: value)),
        ),
        const SizedBox(height: 6),
        _RoleSettingRow(
          label: 'Contrarreloj',
          subtitle: '90 s para debatir y votar',
          lockedText: null,
          value: settings.contrarreloj,
          locked: false,
          modeDisabled: infiltrado,
          onChanged: (value) =>
              onUpdate(settings.copyWith(contrarreloj: value)),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('RONDAS', style: kickerStyle(p)),
                  const SizedBox(height: 2),
                  Text(
                    'Entre $minOnlineRounds y $maxOnlineRounds',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: p.soft,
                    ),
                  ),
                ],
              ),
            ),
            GlassIconButton(
              icon: Icon(Icons.remove, size: 18, color: p.foreground),
              tooltip: 'Menos rondas',
              onTap: settings.rounds > minOnlineRounds
                  ? () =>
                        onUpdate(settings.copyWith(rounds: settings.rounds - 1))
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '${settings.rounds}',
                key: const ValueKey('online-rounds-count'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: p.foreground,
                ),
              ),
            ),
            GlassIconButton(
              icon: Icon(Icons.add, size: 18, color: p.foreground),
              tooltip: 'Más rondas',
              onTap: settings.rounds < maxOnlineRounds
                  ? () =>
                        onUpdate(settings.copyWith(rounds: settings.rounds + 1))
                  : null,
            ),
          ],
        ),
      ],
    );
  }
}

TextStyle _labelStyle(ImpostorPalette p) =>
    TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.foreground);

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final OnlineGameMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Semantics(
      button: true,
      selected: selected,
      label: mode.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.accent : p.glass,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? p.cardInk : p.edge,
              width: selected ? 2 : 1.2,
            ),
            boxShadow: selected ? [hardShadow(p, dy: 3)] : null,
          ),
          child: ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _modeIcon(mode),
                  size: 16,
                  color: selected ? p.onAccent : p.soft,
                ),
                const SizedBox(height: 2),
                Text(
                  mode.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Archivo',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: selected ? p.onAccent : p.foreground,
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

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.category,
    required this.selected,
    required this.onlyOne,
    required this.disabled,
    required this.onTap,
  });

  final CategoryInfo category;
  final bool selected;
  final bool onlyOne;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final enabled = !onlyOne && !disabled;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: category.name,
      child: GestureDetector(
        key: ValueKey('online-category-${category.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: disabled ? 0.35 : (onlyOne ? 0.55 : 1),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? p.accent : p.glass,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: selected ? p.cardInk : p.edge,
                width: selected ? 1.8 : 1.2,
              ),
            ),
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(Icons.check, size: 15, color: p.onAccent),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    category.name,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? p.onAccent : p.foreground,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '(${category.wordCount})',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? p.onAccent.withValues(alpha: 0.78)
                          : p.dim,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HintSettingRow extends StatelessWidget {
  const _HintSettingRow({required this.settings, required this.onUpdate});

  final RoomSettings settings;
  final ValueChanged<RoomSettings> onUpdate;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final camaleon = settings.mode == OnlineGameMode.camaleon;
    final dosPalabras = settings.mode == OnlineGameMode.dosPalabras;
    final preguntas = settings.mode == OnlineGameMode.preguntas;
    final infiltrado = settings.mode == OnlineGameMode.infiltrado;
    final disabled = camaleon || dosPalabras || preguntas || infiltrado;
    final status = infiltrado
        ? 'No aplica en Infiltrado'
        : preguntas
        ? 'No aplica en Preguntas'
        : camaleon
        ? 'No aplica en Camaleón'
        : dosPalabras
        ? 'No aplica en Dos palabras'
        : settings.hint
        ? 'Sí'
        : 'No';
    return Row(
      children: [
        Expanded(
          child: Text(
            disabled ? 'Pista al impostor · $status' : 'Pista al impostor',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: disabled ? p.dim : p.foreground,
            ),
          ),
        ),
        Text(
          status,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: disabled ? p.dim : p.soft,
          ),
        ),
        const SizedBox(width: 6),
        ToggleSwitch(
          value: disabled ? false : settings.hint,
          onChanged: disabled
              ? null
              : (value) => onUpdate(settings.copyWith(hint: value)),
          semanticLabel: 'Pista al impostor',
        ),
      ],
    );
  }
}

class _RoleSettingRow extends StatelessWidget {
  const _RoleSettingRow({
    required this.label,
    required this.subtitle,
    required this.lockedText,
    required this.value,
    required this.locked,
    required this.onChanged,
    this.modeDisabled = false,
  });

  final String label;
  final String subtitle;
  final String? lockedText;
  final bool value;
  final bool locked;
  final ValueChanged<bool> onChanged;
  final bool modeDisabled;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final enabled = !modeDisabled && (!locked || value);
    final hint = modeDisabled
        ? 'No aplica en Infiltrado'
        : (locked && lockedText != null ? lockedText! : subtitle);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: enabled ? p.foreground : p.dim,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                hint,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: (locked || modeDisabled) ? p.dim : p.soft,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        ToggleSwitch(
          value: value,
          onChanged: enabled ? onChanged : null,
          semanticLabel: label,
        ),
      ],
    );
  }
}

class _GuestSettings extends StatelessWidget {
  const _GuestSettings({
    required this.settings,
    required this.playersCount,
    required this.controller,
  });

  final RoomSettings settings;
  final int playersCount;
  final OnlineController controller;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final categories = controller.categories ?? const <CategoryInfo>[];
    final names = <String>[];
    for (final id in settings.categories) {
      final found = categories.where((category) => category.id == id);
      names.add(found.isEmpty ? id : found.first.name);
    }
    final style = TextStyle(
      fontSize: 13,
      height: 1.3,
      fontWeight: FontWeight.w700,
      color: p.foreground,
    );
    final preguntas = settings.mode == OnlineGameMode.preguntas;
    final infiltrado = settings.mode == OnlineGameMode.infiltrado;
    final minPlayers = minOnlinePlayersForMode(settings.mode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Modo: ${settings.mode.label}', style: style),
        if (preguntas) ...[
          const SizedBox(height: 4),
          Text('Categorías: No aplica en Preguntas', style: style),
        ] else ...[
          const SizedBox(height: 4),
          Text(
            'Categorías:',
            style: TextStyle(
              fontSize: 13,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final name in names)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: p.glass,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: p.edge, width: 1.2),
                  ),
                  child: Text(
                    name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: p.foreground,
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Text(
          infiltrado
              ? 'Impostores: No aplica en Infiltrado'
              : 'Impostores: ${settings.impostors}',
          style: style,
        ),
        const SizedBox(height: 4),
        Text('Rondas: ${settings.rounds}', style: style),
        const SizedBox(height: 4),
        Text(
          infiltrado
              ? 'Pista al impostor: No aplica en Infiltrado'
              : preguntas
              ? 'Pista al impostor: No aplica en Preguntas'
              : 'Pista al impostor: ${settings.hint ? 'Sí' : 'No'}',
          style: style,
        ),
        const SizedBox(height: 4),
        Text(
          infiltrado
              ? 'Mr. White: No aplica en Infiltrado'
              : 'Mr. White: ${settings.mrWhite ? 'Sí' : 'No'}',
          style: style,
        ),
        const SizedBox(height: 4),
        Text(
          infiltrado
              ? 'Bufón: No aplica en Infiltrado'
              : 'Bufón: ${settings.bufon ? 'Sí' : 'No'}',
          style: style,
        ),
        const SizedBox(height: 4),
        Text(
          infiltrado
              ? 'Contrarreloj: No aplica en Infiltrado'
              : 'Contrarreloj: ${settings.contrarreloj ? 'Sí' : 'No'}',
          style: style,
        ),
        const SizedBox(height: 12),
        Text(
          'Esperando que el anfitrión empiece… Hay $playersCount de '
          '$minPlayers jugadores.',
          style: TextStyle(
            fontSize: 12.5,
            height: 1.35,
            fontWeight: FontWeight.w800,
            color: p.accent,
          ),
        ),
      ],
    );
  }
}
