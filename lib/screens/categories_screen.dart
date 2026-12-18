import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../content/catalog.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

enum _CategoryFilter { all, easy, spicy }

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({
    super.key,
    required this.initialSelection,
    this.random,
  });

  final Set<String> initialSelection;
  final Random? random;

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late Set<String> _selected;
  late final Random _random;
  String _query = '';
  _CategoryFilter _filter = _CategoryFilter.all;

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initialSelection};
    _random = widget.random ?? Random();
  }

  List<Category> get _visibleCategories {
    final query = normalizeWord(_query.trim());
    return Catalog.builtIn.where((c) {
      if (_filter == _CategoryFilter.spicy && !c.spicy) return false;
      if (_filter == _CategoryFilter.easy && _averageDifficulty(c) > 1.6) {
        return false;
      }
      if (query.isNotEmpty && !normalizeWord(c.name).contains(query)) {
        return false;
      }
      return true;
    }).toList();
  }

  static double _averageDifficulty(Category c) =>
      c.words.fold<int>(0, (sum, w) => sum + w.difficulty) / c.words.length;

  void _toggle(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  void _pickRandom() {
    final pool = [for (final c in Catalog.builtIn) c.id]..shuffle(_random);
    setState(() {
      _selected = pool.take(min(3, pool.length)).toSet();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final visible = _visibleCategories;
    final words = Catalog.byIds(_selected)
        .fold<int>(0, (sum, c) => sum + c.words.length);
    final count = _selected.length;

    return Scaffold(
      backgroundColor: p.background,
      body: AuroraBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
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
                              Text(
                                'Categorías',
                                style: titleStyle(p, size: 26),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 46,
                            child: GlassPanel(
                              borderRadius: 99,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.search, size: 16, color: p.soft),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      onChanged: (value) =>
                                          setState(() => _query = value),
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: p.foreground,
                                      ),
                                      cursorColor: p.accent,
                                      decoration: InputDecoration(
                                        isDense: true,
                                        border: InputBorder.none,
                                        hintText:
                                            'Buscar entre ${Catalog.builtIn.length} categorías',
                                        hintStyle: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: p.soft,
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              vertical: 10,
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _FilterChip(
                                label: 'Todas',
                                selected: _filter == _CategoryFilter.all,
                                onTap: () => setState(
                                  () => _filter = _CategoryFilter.all,
                                ),
                              ),
                              _FilterChip(
                                label: 'Fácil',
                                selected: _filter == _CategoryFilter.easy,
                                onTap: () => setState(
                                  () => _filter = _CategoryFilter.easy,
                                ),
                              ),
                              _FilterChip(
                                label: 'Picante',
                                selected: _filter == _CategoryFilter.spicy,
                                onTap: () => setState(
                                  () => _filter = _CategoryFilter.spicy,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (visible.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Text(
                                'No hay categorías con esa búsqueda',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: p.soft,
                                ),
                              ),
                            ),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: visible.length + 1,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisExtent: 124,
                                  crossAxisSpacing: 9,
                                  mainAxisSpacing: 9,
                                ),
                            itemBuilder: (context, index) {
                              if (index == visible.length) {
                                return _RandomCategoryTile(onTap: _pickRandom);
                              }
                              final c = visible[index];
                              return _CategoryTile(
                                category: c,
                                selected: _selected.contains(c.id),
                                onTap: () => _toggle(c.id),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Row(
                      children: [
                        _DeckStack(count: count),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$count ${count == 1 ? 'mazo' : 'mazos'}',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: p.foreground,
                                ),
                              ),
                              Text(
                                '$words palabras · sin repetir',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: p.soft,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 140,
                          child: PillButton(
                            label: 'Listo',
                            height: 52,
                            onPressed: count == 0
                                ? null
                                : () =>
                                      Navigator.of(context).pop({..._selected}),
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
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? p.card : p.foreground.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(99),
            border: selected ? Border.all(color: p.card, width: 1) : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: selected ? p.cardInk : p.foreground,
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final ink = selected ? p.cardInk : p.foreground;
    final sub = selected
        ? p.cardInk.withValues(alpha: 0.75)
        : p.foreground.withValues(alpha: 0.85);
    final content = Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(13, 10, 12, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Transform.rotate(
                angle: -0.08,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.cardInk, width: 1.5),
                    boxShadow: [hardShadow(p, dy: 2)],
                  ),
                  child: Text(
                    categoryEmoji(category.icon),
                    style: const TextStyle(fontSize: 24, height: 1.1),
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: EdgeInsets.only(right: 0),
                child: Text(
                  category.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.08,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${category.words.length} palabras',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: sub,
                ),
              ),
            ],
          ),
        ),
        if (selected)
          Positioned(
            right: 9,
            top: 9,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: p.cardInk,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check, size: 14, color: p.card),
            ),
          ),
      ],
    );

    if (selected) {
      return HoloFrame(
        borderRadius: 22,
        borderWidth: 2.5,
        onTap: onTap,
        semanticLabel: '${category.name}, seleccionada',
        child: content,
      );
    }
    return GlassPanel(
      borderRadius: 22,
      padding: EdgeInsets.zero,
      onTap: onTap,
      semanticLabel: category.name,
      child: content,
    );
  }
}

class _RandomCategoryTile extends StatelessWidget {
  const _RandomCategoryTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return GlassPanel(
      borderRadius: 22,
      padding: EdgeInsets.zero,
      onTap: onTap,
      semanticLabel: 'Al azar',
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 10, 12, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.rotate(
                  angle: -0.08,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.cardInk, width: 1.5),
                      boxShadow: [hardShadow(p, dy: 2)],
                    ),
                    child: Text(
                      categoryEmoji(CategoryIcon.random),
                      style: const TextStyle(fontSize: 24, height: 1.1),
                    ),
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: EdgeInsets.only(right: 0),
                  child: Text(
                    'Al azar',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.08,
                      fontWeight: FontWeight.w900,
                      color: p.foreground,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'sorpresa',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: p.foreground.withValues(alpha: 0.85),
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

class _DeckStack extends StatelessWidget {
  const _DeckStack({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    Widget card(Color color, double angle, {Widget? child}) => Transform.rotate(
      angle: angle,
      child: Container(
        width: 40,
        height: 46,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(child: child),
      ),
    );
    return SizedBox(
      width: 46,
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          card(p.card, -0.2),
          card(p.accent, -0.04),
          card(
            p.card,
            0.14,
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: p.cardInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
