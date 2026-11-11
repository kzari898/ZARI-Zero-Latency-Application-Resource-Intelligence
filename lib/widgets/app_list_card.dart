// lib/widgets/app_list_card.dart
// Reusable card: pinned apps (green) or blacklisted apps (red)
// Featuring dynamic installed app detection and quick-tap searchable picker.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants/glass_constants.dart';
import '../services/app_name_matcher.dart';
import '../services/installed_apps_service.dart';

class AppListCard extends ConsumerStatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final List<String> apps;
  final List<String> excludedApps;
  final Future<void> Function(String) onAdd;
  final Future<void> Function(String) onRemove;

  const AppListCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.apps,
    this.excludedApps = const [],
    required this.onAdd,
    required this.onRemove,
  });

  @override
  ConsumerState<AppListCard> createState() => _AppListCardState();
}

class _AppListCardState extends ConsumerState<AppListCard> {
  final _searchCtrl = TextEditingController();
  final _focusNode = FocusNode();
  bool _adding = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() {
        _searchQuery = _searchCtrl.text.trim();
      });
    });
  }

  void _submitCustom() {
    final v = _searchCtrl.text.trim();
    if (v.isEmpty) return;
    _selectApp(v);
  }

  void _selectApp(String appName) {
    widget.onAdd(appName);
    _searchCtrl.clear();
    setState(() => _adding = false);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  IconData _getAppIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('steam') ||
        lower.contains('game') ||
        lower.contains('riot') ||
        lower.contains('league') ||
        lower.contains('valorant') ||
        lower.contains('epic') ||
        lower.contains('xbox') ||
        lower.contains('gun') ||
        lower.contains('gta') ||
        lower.contains('cyberpunk') ||
        lower.contains('solitaire')) {
      return Icons.sports_esports_rounded;
    }
    if (lower.contains('code') ||
        lower.contains('studio') ||
        lower.contains('idea') ||
        lower.contains('pycharm') ||
        lower.contains('terminal') ||
        lower.contains('git')) {
      return Icons.code_rounded;
    }
    if (lower.contains('chrome') ||
        lower.contains('edge') ||
        lower.contains('firefox') ||
        lower.contains('brave') ||
        lower.contains('browser')) {
      return Icons.language_rounded;
    }
    if (lower.contains('whatsapp') ||
        lower.contains('discord') ||
        lower.contains('telegram') ||
        lower.contains('slack') ||
        lower.contains('teams')) {
      return Icons.chat_bubble_outline_rounded;
    }
    return Icons.apps_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final c = widget.color;
    final installedAppsAsync = ref.watch(installedAppsProvider);
    final effectiveApps = widget.apps
        .where((app) => !AppNameMatcher.anyMatch(widget.excludedApps, app))
        .toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14162A) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: c.withValues(alpha: 0.25), width: 1.5),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header Row ──────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(widget.icon, color: c, size: 16),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title,
                        style: theme.textTheme.labelSmall?.copyWith(color: c)),
                    Text(widget.subtitle, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  _adding
                      ? Icons.close_rounded
                      : Icons.add_circle_outline_rounded,
                  color: c,
                  size: 20,
                ),
                onPressed: () {
                  setState(() {
                    _adding = !_adding;
                    if (_adding) {
                      _searchCtrl.clear();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _focusNode.requestFocus();
                      });
                    }
                  });
                },
                tooltip: _adding ? 'Close picker' : 'Add app from installed apps',
                style: IconButton.styleFrom(
                  backgroundColor: c.withValues(alpha: 0.08),
                  padding: const EdgeInsets.all(6),
                ),
              ),
            ],
          ),

          // ── Interactive App Picker Dropdown ─────────────────
          if (_adding) ...[
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0D0E1A) : GlassConstants.inputBackground,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.withValues(alpha: 0.35), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: c.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Search Input Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, size: 16, color: c),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            focusNode: _focusNode,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search or filter installed apps & games...',
                              hintStyle: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 12,
                                color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 6),
                            ),
                            onSubmitted: (_) => _submitCustom(),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 14),
                            color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => _searchCtrl.clear(),
                          ),
                        const SizedBox(width: 6),
                        // Refresh installed apps scan button
                        IconButton(
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          color: c,
                          tooltip: 'Rescan computer for installed apps',
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(),
                          onPressed: () =>
                              ref.read(installedAppsProvider.notifier).refresh(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, thickness: 1),

                  // Installed Apps List Container
                  installedAppsAsync.when(
                    loading: () => Container(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: c,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Scanning PC for installed applications...',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11,
                              color: c.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    error: (err, _) => Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Could not scan apps ($err)',
                              style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 11,
                                color: GlassConstants.neonRed,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _submitCustom,
                            child: const Text('Add manually'),
                          ),
                        ],
                      ),
                    ),
                    data: (allApps) {
                      // Filter out apps already present in widget.apps or in widget.excludedApps (mutual exclusivity)
                      final available = allApps.where((app) {
                        if (AppNameMatcher.anyMatch(widget.apps, app)) return false;
                        if (AppNameMatcher.anyMatch(widget.excludedApps, app)) return false;
                        if (_searchQuery.isEmpty) return true;
                        return app
                            .toLowerCase()
                            .contains(_searchQuery.toLowerCase());
                      }).toList();

                      final hasExactMatch = available.any((a) =>
                          a.toLowerCase() == _searchQuery.toLowerCase());

                      return ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 200),
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          children: [
                            // Option to add custom input if user typed something not matched
                            if (_searchQuery.isNotEmpty && !hasExactMatch)
                              InkWell(
                                onTap: _submitCustom,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: c.withValues(alpha: 0.08),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.add_rounded, size: 16, color: c),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Add custom: "$_searchQuery"',
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: c,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                            if (available.isEmpty && _searchQuery.isNotEmpty && hasExactMatch)
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Center(
                                  child: Text(
                                    'App already added to list',
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 11,
                                      color: c.withValues(alpha: 0.6),
                                    ),
                                  ),
                                ),
                              )
                            else if (available.isEmpty && _searchQuery.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Center(
                                  child: Text(
                                    'All discovered apps are already added',
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 11,
                                      color: c.withValues(alpha: 0.6),
                                    ),
                                  ),
                                ),
                              )
                            else
                              ...available.map((app) {
                                final icon = _getAppIcon(app);
                                return InkWell(
                                  onTap: () => _selectApp(app),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 7),
                                    child: Row(
                                      children: [
                                        Icon(icon,
                                            size: 15,
                                            color: c.withValues(alpha: 0.75)),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            app,
                                            style: TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary,
                                            ),
                                          ),
                                        ),
                                        Icon(Icons.add_circle_outline_rounded,
                                            size: 14,
                                            color: c.withValues(alpha: 0.5)),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],

          // ── Empty state when no apps in list ─────────────────
          if (effectiveApps.isEmpty && !_adding) ...[
            const SizedBox(height: 16),
            Center(
              child: Text(
                'No apps added yet. Click + to select installed apps.',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11,
                  color: c.withValues(alpha: 0.55),
                ),
              ),
            ),
          ],

          // ── Active Chips List ────────────────────────────────
          if (effectiveApps.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: effectiveApps.map((app) {
                final icon = _getAppIcon(app);
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  child: Chip(
                    avatar: Icon(icon, size: 13, color: c),
                    label: Text(
                      app,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11,
                        color: c,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    backgroundColor: c.withValues(alpha: 0.08),
                    side: BorderSide(color: c.withValues(alpha: 0.30)),
                    deleteIcon: Icon(Icons.close_rounded, size: 14, color: c),
                    onDeleted: () => widget.onRemove(app),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
