import 'package:flutter/material.dart';

import '../../data/app_state.dart';
import '../../services/cloudinary_service.dart';
import '../../theme/app_theme.dart';
import '../home_screen.dart';

class ManageBannersScreen extends StatefulWidget {
  final AppState appState;

  const ManageBannersScreen({super.key, required this.appState});

  @override
  State<ManageBannersScreen> createState() => _ManageBannersScreenState();
}

class _ManageBannersScreenState extends State<ManageBannersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedType = 'All';

  static const List<String> _typeFilters = ['All', 'Live Uploads', 'Built-in'];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmDeleteBanner(Map<String, dynamic> banner) async {
    final id = banner['id'] as String?;
    final title = (banner['title'] as String?) ?? 'Banner';
    await showDialog<void>(
      context: context,
      builder: (dCtx) {
        bool deleting = false;
        return StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.delete_sweep_rounded,
                    color: AppTheme.error, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Remove Banner?',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.error,
                    ),
                  ),
                ),
              ],
            ),
            content: Text(
              'Remove "$title" from the storefront offers carousel?',
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppTheme.textSecondary,
              ),
            ),
            actions: [
              TextButton(
                onPressed: deleting ? null : () => Navigator.pop(dCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.error,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(94, 40),
                ),
                onPressed: deleting
                    ? null
                    : () async {
                        setDialogState(() => deleting = true);
                        final messenger = ScaffoldMessenger.of(context);
                        final err = await widget.appState.deleteBanner(
                          bannerId: id,
                          title: title,
                        );
                        if (dCtx.mounted) Navigator.pop(dCtx);
                        messenger.showSnackBar(
                          SnackBar(
                            content:
                                Text(err ?? 'Removed banner "$title".'),
                            backgroundColor:
                                err != null ? AppTheme.error : AppTheme.success,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                child: Text(deleting ? 'Removing...' : 'Remove'),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
        title: const Text(
          'Offer Banners',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: AnimatedBuilder(
        animation: widget.appState,
        builder: (context, _) {
          final allBanners = widget.appState.activeBanners;
          final q = _searchQuery.trim().toLowerCase();
          final qTokens =
              q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

          final filtered = allBanners.where((b) {
            final isLive = ((b['id'] as String?) ?? '').isNotEmpty;
            if (_selectedType == 'Live Uploads' && !isLive) return false;
            if (_selectedType == 'Built-in' && isLive) return false;
            if (qTokens.isEmpty) return true;
            final haystack = [
              b['title'] ?? '',
              b['subtitle'] ?? '',
              b['offerBadge'] ?? '',
              b['category'] ?? '',
              b['tag'] ?? '',
            ].join(' ').toLowerCase();
            return qTokens.every(haystack.contains);
          }).toList();

          return Column(
            children: [
              // Summary Header + Add CTA
              Container(
                margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTheme.primaryDark, AppTheme.primary],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppTheme.secondary.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.campaign_rounded,
                          color: Color(0xFFFFE082), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${allBanners.length} Active Offer Banners',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Tap any banner to preview offers or remove it',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () =>
                          showUploadBannerDialog(context, widget.appState),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.secondary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text(
                        'Upload',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search banners by title, offer, category...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),

              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  itemCount: _typeFilters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final filter = _typeFilters[idx];
                    final selected = _selectedType == filter;
                    return ChoiceChip(
                      label: Text(filter),
                      selected: selected,
                      selectedColor: AppTheme.primaryDark,
                      backgroundColor: AppTheme.surface,
                      side: BorderSide(
                        color:
                            selected ? AppTheme.primaryDark : AppTheme.divider,
                      ),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : AppTheme.textSecondary,
                      ),
                      onSelected: (_) => setState(() => _selectedType = filter),
                    );
                  },
                ),
              ),

              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No offer banners found.',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final b = filtered[idx];
                          final originalIdx = allBanners.indexOf(b);
                          final isLive =
                              ((b['id'] as String?) ?? '').isNotEmpty;
                          final title = (b['title'] as String?) ?? '';
                          final subtitle = (b['subtitle'] as String?) ?? '';
                          final badge =
                              (b['offerBadge'] as String?) ?? 'OFFER';
                          final cat = (b['category'] as String?) ?? 'All';
                          final img = (b['image'] as String?) ?? '';
                          final isNet = img.startsWith('http://') ||
                              img.startsWith('https://');

                          return InkWell(
                            onTap: originalIdx < 0
                                ? null
                                : () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => BannerOffersScreen(
                                          appState: widget.appState,
                                          initialBannerIndex: originalIdx,
                                        ),
                                      ),
                                    ),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppTheme.divider),
                              ),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      width: 64,
                                      height: 64,
                                      color: AppTheme.surfaceVariant,
                                      child: img.isEmpty
                                          ? const Icon(Icons.campaign_rounded,
                                              color: AppTheme.secondary,
                                              size: 26)
                                          : (isNet
                                              ? Image.network(
                                                  img,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      const Icon(
                                                    Icons.image_not_supported,
                                                    color: AppTheme.textLight,
                                                  ),
                                                )
                                              : Image.asset(
                                                  img,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      const Icon(
                                                    Icons.image_not_supported,
                                                    color: AppTheme.textLight,
                                                  ),
                                                )),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppTheme.secondary
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                badge,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppTheme.secondary,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: isLive
                                                    ? AppTheme.success
                                                        .withValues(alpha: 0.12)
                                                    : AppTheme.surfaceVariant,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                isLive ? 'LIVE' : cat,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: isLive
                                                      ? AppTheme.success
                                                      : AppTheme.textSecondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                        if (subtitle.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            subtitle,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove banner',
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                      color: AppTheme.error,
                                    ),
                                    onPressed: () => _confirmDeleteBanner(b),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

Future<void> showUploadBannerDialog(
  BuildContext context,
  AppState appState,
) async {
  final titleCtrl = TextEditingController();
  final subtitleCtrl = TextEditingController();
  final badgeCtrl = TextEditingController(text: 'FLAT 25% OFF');
  final formKey = GlobalKey<FormState>();
  final cloudinary = CloudinaryService();

  final catOptions = appState.allCategories.where((c) => c != 'All').toList();
  String selectedCategory =
      catOptions.isNotEmpty ? catOptions.first : 'Sarees';
  String? uploadedBannerUrl;
  bool isUploading = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Upload Offer Banner',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 340,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: isUploading
                      ? null
                      : () async {
                          setDialogState(() => isUploading = true);
                          final url = await cloudinary.uploadBannerImage();
                          if (!ctx.mounted) return;
                          setDialogState(() {
                            uploadedBannerUrl = url;
                            isUploading = false;
                          });
                        },
                  icon: isUploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(
                    uploadedBannerUrl == null
                        ? 'Select Banner Image *'
                        : 'Change Banner Image',
                  ),
                ),
                if (uploadedBannerUrl != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      uploadedBannerUrl!,
                      height: 110,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Banner Title *',
                    hintText: 'e.g. Festive Silk Edit',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter title' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: subtitleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Offer Description *',
                    hintText: 'e.g. Flat 25% Off on Kanjivaram Sarees',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter offer details'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: badgeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Offer Badge',
                    hintText: 'e.g. FLAT 25% OFF',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: selectedCategory,
                  decoration: const InputDecoration(labelText: 'Target Category'),
                  items: catOptions
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedCategory = v);
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
            onPressed: isUploading
                ? null
                : () async {
                    if (!formKey.currentState!.validate()) return;
                    if (uploadedBannerUrl == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please upload a banner image first.'),
                          backgroundColor: AppTheme.warning,
                        ),
                      );
                      return;
                    }
                    await appState.addBanner(
                      title: titleCtrl.text.trim(),
                      subtitle: subtitleCtrl.text.trim(),
                      offerBadge: badgeCtrl.text.trim().isEmpty
                          ? 'SPECIAL OFFER'
                          : badgeCtrl.text.trim(),
                      category: selectedCategory,
                      imageUrl: uploadedBannerUrl!,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Banner published & users notified!'),
                          backgroundColor: AppTheme.success,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
            child: const Text('Publish Banner'),
          ),
        ],
      ),
    ),
  );
}
