import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../providers/app_providers.dart';
import '../../../../shared/models/domain_models.dart';
import 'composer_sheets.dart';

/// Compact bottom message composer with an on-demand expandable toolbar
/// for Image Upload, Plugins, Tools, and logical Model Selection.
class ExpandableMessageComposer extends ConsumerStatefulWidget {
  const ExpandableMessageComposer({
    super.key,
    required this.controller,
    required this.isGenerating,
    required this.onSend,
    required this.onPickGallery,
    required this.onCaptureCamera,
    required this.onUseSampleRoom,
    required this.onToolPrompt,
  });

  final TextEditingController controller;
  final bool isGenerating;
  final VoidCallback onSend;
  final VoidCallback onPickGallery;
  final VoidCallback onCaptureCamera;
  final VoidCallback onUseSampleRoom;
  final void Function(String prompt) onToolPrompt;

  @override
  ConsumerState<ExpandableMessageComposer> createState() =>
      _ExpandableMessageComposerState();
}

class _ExpandableMessageComposerState
    extends ConsumerState<ExpandableMessageComposer> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatControllerProvider);
    final plugins = ref.watch(pluginsProvider);
    final enabledPluginCount = plugins.where((p) => p.isEnabled).length;
    final modelKey = ref.watch(selectedModelKeyProvider);
    final modelProfiles = ref.watch(modelProfilesProvider);
    final activeModel = modelProfiles.firstWhere(
      (m) => m.key == modelKey,
      orElse: () => modelProfiles.first,
    );
    final theme = Theme.of(context);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardBg,
        boxShadow: AppTokens.composerShadow,
        border: Border(
          top: BorderSide(color: AppColors.divider, width: 0.6),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        MediaQuery.of(context).padding.bottom > 0 ? 6 : 10,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Expandable Toolbar (hidden by default so chat gets maximum height)
          AnimatedCrossFade(
            duration: AppTokens.animFast,
            crossFadeState: _isExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _ToolbarChip(
                      icon: Icons.add_photo_alternate_outlined,
                      label: 'Photo',
                      onTap: () => showImageUploadBottomSheet(
                        context,
                        onPickGallery: widget.onPickGallery,
                        onCaptureCamera: widget.onCaptureCamera,
                        onUseSampleRoom: widget.onUseSampleRoom,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ToolbarChip(
                      icon: Icons.extension_outlined,
                      label: 'Plugins ($enabledPluginCount)',
                      isHighlighted: enabledPluginCount > 0,
                      onTap: () => showPluginsBottomSheet(context),
                    ),
                    const SizedBox(width: 8),
                    _ToolbarChip(
                      icon: Icons.handyman_outlined,
                      label: 'Tools',
                      onTap: () => showToolsBottomSheet(
                        context,
                        onSelectTool: widget.onToolPrompt,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ToolbarChip(
                      icon: Icons.auto_awesome_outlined,
                      label: activeModel.name,
                      onTap: () => showModelSelectorBottomSheet(context),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Attachment previews
          if (chatState.pendingAttachments.isNotEmpty)
            SizedBox(
              height: 68,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 8),
                itemCount: chatState.pendingAttachments.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final att = chatState.pendingAttachments[index];
                  return _AttachmentPreviewTile(
                    attachment: att,
                    onRemove: () => ref
                        .read(chatControllerProvider.notifier)
                        .removeAttachment(att.id),
                  );
                },
              ),
            ),

          // Default compact input row
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Expand/Attach toggle button
              IconButton(
                tooltip: _isExpanded ? 'Hide tools' : 'More tools & plugins',
                style: IconButton.styleFrom(
                  backgroundColor: _isExpanded
                      ? AppColors.sageTint
                      : AppColors.secondaryBg,
                  foregroundColor: _isExpanded
                      ? AppColors.primaryAccent
                      : AppColors.textPrimary,
                  minimumSize: const Size(40, 40),
                ),
                onPressed: () => setState(() => _isExpanded = !_isExpanded),
                icon: AnimatedRotation(
                  turns: _isExpanded ? 0.125 : 0,
                  duration: AppTokens.animFast,
                  child: const Icon(Icons.add_rounded, size: 22),
                ),
              ),
              const SizedBox(width: 6),
              // Quick image upload button
              IconButton(
                tooltip: 'Upload room photo',
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.secondaryBg,
                  foregroundColor: AppColors.textPrimary,
                  minimumSize: const Size(40, 40),
                ),
                onPressed: () => showImageUploadBottomSheet(
                  context,
                  onPickGallery: widget.onPickGallery,
                  onCaptureCamera: widget.onCaptureCamera,
                  onUseSampleRoom: widget.onUseSampleRoom,
                ),
                icon: const Icon(Icons.camera_alt_outlined, size: 19),
              ),
              const SizedBox(width: 8),
              // Text input
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 110),
                  child: TextField(
                    controller: widget.controller,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => widget.onSend(),
                    style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14.5),
                    decoration: InputDecoration(
                      hintText: 'Ask Chaukath anything...',
                      filled: true,
                      fillColor: AppColors.primaryBg,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(
                          color: AppColors.borderSubtle,
                          width: 0.9,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(
                          color: AppColors.primaryAccent,
                          width: 1.3,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Send button
              IconButton.filled(
                tooltip: 'Send message',
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.primaryAccent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.borderSubtle,
                  minimumSize: const Size(42, 42),
                ),
                onPressed: widget.isGenerating ? null : widget.onSend,
                icon: widget.isGenerating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.arrow_upward_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ToolbarChip extends StatelessWidget {
  const _ToolbarChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isHighlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isHighlighted ? AppColors.sageTint : AppColors.primaryBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isHighlighted
                ? AppColors.sageAccent.withValues(alpha: 0.4)
                : AppColors.borderSubtle,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isHighlighted
                  ? AppColors.primaryAccent
                  : AppColors.textPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontSize: 12.5,
                color: isHighlighted
                    ? AppColors.primaryAccent
                    : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachmentPreviewTile extends StatelessWidget {
  const _AttachmentPreviewTile({
    required this.attachment,
    required this.onRemove,
  });

  final MessageAttachment attachment;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 60,
            height: 60,
            child: attachment.assetPath != null
                ? Image.asset(attachment.assetPath!, fit: BoxFit.cover)
                : attachment.previewBytes != null
                    ? Image.memory(
                        attachment.previewBytes!,
                        fit: BoxFit.cover,
                      )
                    : attachment.localFilePath != null
                        ? Image.file(
                            File(attachment.localFilePath!),
                            fit: BoxFit.cover,
                          )
                        : Container(color: AppColors.secondaryBg),
          ),
        ),
        Positioned(
          top: -4,
          right: -4,
          child: InkWell(
            onTap: onRemove,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: AppColors.textPrimary,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close_rounded, size: 13, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}
