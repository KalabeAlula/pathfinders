import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../../../app/theme/app_tokens.dart';
import '../../../../app/widgets/cached_network_media.dart';
import '../../../../core/config/gif_config.dart';
import '../../../pet/domain/ethiopian_pet.dart';
import '../../../pet/domain/pet_mood.dart';
import '../../../pet/presentation/sticker_assets.dart';
import '../../data/giphy_client.dart';

/// Opens the 2-tab Stickers | GIFs picker and returns the chosen media URL,
/// or null when the member backs out without choosing.
Future<String?> showGifPickerSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const GifPickerSheet(),
  );
}

class GifPickerSheet extends StatefulWidget {
  const GifPickerSheet({super.key});

  @override
  State<GifPickerSheet> createState() => _GifPickerSheetState();
}

class _GifPickerSheetState extends State<GifPickerSheet> {
  final _search = TextEditingController();
  final _httpClient = http.Client();
  late final _giphy = GiphyClient(_httpClient);
  Timer? _debounce;

  String _selectedPetId = 'fox';
  List<GifResult> _results = const [];
  bool _loading = true;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _load(null);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _httpClient.close();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _load(value.trim()),
    );
  }

  Future<void> _load(String? query) async {
    if (!GifConfig.isConfigured) {
      setState(() => _loading = false);
      return;
    }

    final requestId = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = query == null || query.isEmpty
          ? await _giphy.trending()
          : await _giphy.search(query);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } on GifSearchFailure catch (failure) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = failure.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final size = MediaQuery.sizeOf(context);

    return DefaultTabController(
      length: 2,
      child: Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: SizedBox(
          height: math.min(size.height * 0.72, size.height - inset - 80),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TabBar(
                  dividerColor: scheme.outlineVariant.withValues(alpha: 0.4),
                  tabs: const [
                    Tab(text: 'Stickers'),
                    Tab(text: 'GIFs'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _stickersTab(theme, scheme),
                    _gifsTab(theme, scheme),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stickersTab(ThemeData theme, ColorScheme scheme) {
    final stickerUrls = [
      for (final mood in PetMood.values)
        ...PetStickerAssets.expressionsFor(_selectedPetId, mood),
    ];

    return Column(
      children: [
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: EthiopianPet.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final pet = EthiopianPet.values[index];
              final selected = pet.id == _selectedPetId;
              return ChoiceChip(
                selected: selected,
                showCheckmark: false,
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedPetId = pet.id);
                },
                avatar: Image.asset(
                  petAvatarAssetPath(pet.id),
                  width: 20,
                  height: 20,
                ),
                label: Text(switch (pet.id) {
                  'fox' => 'Fox',
                  'seagull' => 'Seagull',
                  'dog' => 'Dog',
                  'orangutan' => 'Orangutan',
                  final id => id,
                }),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: stickerUrls.length,
            itemBuilder: (context, index) {
              final url = stickerUrls[index];
              return Material(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.of(context).pop(url);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: CachedNetworkMedia(
                      url: url,
                      fit: BoxFit.contain,
                      placeholder: const SizedBox.shrink(),
                      errorWidget: Icon(
                        Icons.broken_image_outlined,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _gifsTab(ThemeData theme, ColorScheme scheme) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TextField(
            controller: _search,
            onChanged: _onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search GIPHY',
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              filled: true,
              fillColor: scheme.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(child: _content(theme, scheme)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Powered by '),
                TextSpan(
                  text: 'GIPHY',
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }

  Widget _content(ThemeData theme, ColorScheme scheme) {
    if (!GifConfig.isConfigured) {
      return _Message(
        icon: Icons.key_off_rounded,
        title: 'GIF search is not set up in this build',
        body:
            'Add a GIPHY_API_KEY entry to mapbox.env.json and rebuild to '
            'turn the picker on.',
      );
    }

    final error = _error;
    if (error != null) {
      final query = _search.text.trim();
      return _Message(
        icon: Icons.cloud_off_rounded,
        title: 'GIPHY did not answer',
        body: error,
        action: TextButton(
          onPressed: () => _load(query.isEmpty ? null : query),
          child: const Text('Try again'),
        ),
      );
    }

    if (_loading && _results.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (_results.isEmpty) {
      return const _Message(
        icon: Icons.gif_box_outlined,
        title: 'No GIFs found',
        body: 'Try a different search.',
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: _results.length,
      itemBuilder: (context, index) =>
          _GifTile(gif: _results[index], scheme: scheme),
    );
  }
}

class _GifTile extends StatelessWidget {
  const _GifTile({required this.gif, required this.scheme});

  final GifResult gif;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: gif.title,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            Navigator.of(context).pop(gif.url);
          },
          child: Image.network(
            gif.previewUrl,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : ColoredBox(color: scheme.surfaceContainerHigh),
            errorBuilder: (_, _, _) => ColoredBox(
              color: scheme.surfaceContainerHigh,
              child: Icon(
                Icons.gif_box_outlined,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 26, color: scheme.onSurfaceVariant),
            const SizedBox(height: AppSpacing.sm),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 2),
            Text(
              body,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 4), action!],
          ],
        ),
      ),
    );
  }
}
