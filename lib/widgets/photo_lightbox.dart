import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:tickx/styles.dart';

/// Visor modal de imágenes para escritorio con zoom, paneo y navegación por teclado.
class PhotoLightbox extends StatefulWidget {
  final List<String> imagePaths;
  final int initialIndex;
  final String? title;

  const PhotoLightbox({
    super.key,
    required this.imagePaths,
    this.initialIndex = 0,
    this.title,
  });

  /// Abre el visor modal centrado sobre la imagen en [initialIndex].
  static Future<void> show(
    BuildContext context, {
    required List<String> imagePaths,
    int initialIndex = 0,
    String? title,
  }) {
    if (imagePaths.isEmpty) {
      return Future<void>.value();
    }
    final safeIndex = initialIndex.clamp(0, imagePaths.length - 1);
    return showDialog<void>(
      context: context,
      barrierColor: const Color(0xD90F172A),
      builder: (context) => PhotoLightbox(
        imagePaths: imagePaths,
        initialIndex: safeIndex,
        title: title,
      ),
    );
  }

  @override
  State<PhotoLightbox> createState() => _PhotoLightboxState();
}

class _PhotoLightboxState extends State<PhotoLightbox> {
  static const Color _stageColor = Color(0xFF0F172A);
  static const Color _chromeColor = Color(0xFF1E293B);
  static const Color _chromeBorder = Color(0xFF334155);
  static const Color _mutedInk = Color(0xFF94A3B8);

  late int _currentIndex;
  late final TransformationController _transformationController;
  double _zoomScale = 1.0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.imagePaths.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.imagePaths.length - 1);
    _transformationController = TransformationController()
      ..addListener(_handleTransformChanged);
  }

  @override
  void dispose() {
    _transformationController.removeListener(_handleTransformChanged);
    _transformationController.dispose();
    super.dispose();
  }

  void _handleTransformChanged() {
    final nextScale = _transformationController.value.getMaxScaleOnAxis();
    if ((nextScale - _zoomScale).abs() > 0.01 && mounted) {
      setState(() => _zoomScale = nextScale);
    }
  }

  bool get _hasImages => widget.imagePaths.isNotEmpty;
  bool get _canGoPrev => _hasImages && _currentIndex > 0;
  bool get _canGoNext =>
      _hasImages && _currentIndex < widget.imagePaths.length - 1;

  void _selectIndex(int index) {
    if (!_hasImages ||
        index < 0 ||
        index >= widget.imagePaths.length ||
        index == _currentIndex) {
      return;
    }
    setState(() {
      _currentIndex = index;
      _zoomScale = 1.0;
    });
    _transformationController.value = Matrix4.identity();
  }

  void _goPrevious() {
    if (_canGoPrev) {
      _selectIndex(_currentIndex - 1);
    }
  }

  void _goNext() {
    if (_canGoNext) {
      _selectIndex(_currentIndex + 1);
    }
  }

  void _setZoom(double targetScale) {
    final clamped = targetScale.clamp(0.5, 4.0).toDouble();
    if ((clamped - 1.0).abs() < 0.02) {
      _resetZoom();
      return;
    }
    _transformationController.value = Matrix4.diagonal3Values(
      clamped,
      clamped,
      1.0,
    );
    if (mounted) {
      setState(() => _zoomScale = clamped);
    }
  }

  void _resetZoom() {
    _transformationController.value = Matrix4.identity();
    if (mounted) {
      setState(() => _zoomScale = 1.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.imagePaths.length;
    final currentPath = _hasImages ? widget.imagePaths[_currentIndex] : '';
    final fileName = _hasImages ? p.basename(currentPath) : '';

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowLeft): _goPrevious,
        const SingleActivator(LogicalKeyboardKey.arrowRight): _goNext,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: Dialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180, maxHeight: 820),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: _stageColor,
                borderRadius: AppRadii.xlBorder,
                border: Border.all(color: _chromeBorder),
                boxShadow: AppShadows.floating,
              ),
              child: Column(
                children: [
                  _buildHeaderBar(
                    context: context,
                    fileName: fileName,
                    total: total,
                  ),
                  Expanded(
                    child: _buildStage(
                      currentPath: currentPath,
                      fileName: fileName,
                      total: total,
                    ),
                  ),
                  _buildFooterBar(total: total),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBar({
    required BuildContext context,
    required String fileName,
    required int total,
  }) {
    final counterText = _hasImages
        ? '${_currentIndex + 1} de $total'
        : '0 de 0';
    final zoomPercent = '${(_zoomScale * 100).round()}%';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: const BoxDecoration(
        color: _chromeColor,
        border: Border(bottom: BorderSide(color: _chromeBorder)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF1D4ED8).withValues(alpha: 0.25),
              borderRadius: AppRadii.pillBorder,
              border: Border.all(
                color: const Color(0xFF60A5FA).withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              counterText,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fileName.isEmpty ? 'Sin imagen' : fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                if (widget.title != null && widget.title!.trim().isNotEmpty)
                  Text(
                    widget.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _mutedInk),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          _LightboxToolbarButton(
            icon: Icons.zoom_out_rounded,
            tooltip: 'Alejar',
            onPressed: _zoomScale > 0.55
                ? () => _setZoom(_zoomScale - 0.25)
                : null,
          ),
          const SizedBox(width: AppSpacing.xxs),
          Tooltip(
            message: 'Restablecer zoom',
            child: InkWell(
              onTap: _resetZoom,
              borderRadius: AppRadii.smBorder,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _stageColor,
                  borderRadius: AppRadii.smBorder,
                  border: Border.all(color: _chromeBorder),
                ),
                child: Text(
                  zoomPercent,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xxs),
          _LightboxToolbarButton(
            icon: Icons.zoom_in_rounded,
            tooltip: 'Acercar',
            onPressed: _zoomScale < 3.95
                ? () => _setZoom(_zoomScale + 0.25)
                : null,
          ),
          Container(
            width: 1,
            height: 22,
            margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            color: _chromeBorder,
          ),
          _LightboxToolbarButton(
            icon: Icons.close_rounded,
            tooltip: 'Cerrar',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildStage({
    required String currentPath,
    required String fileName,
    required int total,
  }) {
    if (!_hasImages) {
      return _buildMissingImageCard('Sin archivo');
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onDoubleTap: () => _zoomScale > 1.05 ? _resetZoom() : _setZoom(2.0),
          child: InteractiveViewer(
            transformationController: _transformationController,
            minScale: 0.5,
            maxScale: 4.5,
            boundaryMargin: const EdgeInsets.all(64),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Image.file(
                  File(currentPath),
                  key: ValueKey<String>(currentPath),
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return _buildMissingImageCard(fileName);
                  },
                ),
              ),
            ),
          ),
        ),
        if (total > 1) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: AppSpacing.md),
              child: _LightboxNavButton(
                icon: Icons.chevron_left_rounded,
                tooltip: 'Anterior',
                onPressed: _canGoPrev ? _goPrevious : null,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: AppSpacing.md),
              child: _LightboxNavButton(
                icon: Icons.chevron_right_rounded,
                tooltip: 'Siguiente',
                onPressed: _canGoNext ? _goNext : null,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMissingImageCard(String fileName) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: _chromeColor,
          borderRadius: AppRadii.lgBorder,
          border: Border.all(color: _chromeBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: _stageColor,
                borderRadius: AppRadii.mdBorder,
                border: Border.all(color: _chromeBorder),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.broken_image_outlined,
                size: 28,
                color: _mutedInk,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const Text(
              'No se pudo cargar la imagen',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              fileName,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFFCBD5E1),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'El archivo no existe o está dañado.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: _mutedInk),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooterBar({required int total}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: const BoxDecoration(
        color: _chromeColor,
        border: Border(top: BorderSide(color: _chromeBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (total > 1) ...[
            SizedBox(
              height: 52,
              child: ListView.separated(
                shrinkWrap: true,
                scrollDirection: Axis.horizontal,
                itemCount: total,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AppSpacing.xs),
                itemBuilder: (context, index) {
                  final path = widget.imagePaths[index];
                  final isSelected = index == _currentIndex;
                  return Tooltip(
                    message: p.basename(path),
                    child: InkWell(
                      onTap: () => _selectIndex(index),
                      borderRadius: AppRadii.smBorder,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        width: 68,
                        height: 52,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: _stageColor,
                          borderRadius: AppRadii.smBorder,
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFF60A5FA)
                                : _chromeBorder,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.file(
                              File(path),
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return const Center(
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    size: 18,
                                    color: _mutedInk,
                                  ),
                                );
                              },
                            ),
                            if (!isSelected)
                              Container(
                                color: _stageColor.withValues(alpha: 0.35),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          const Text(
            'Usa las flechas Izq/Der para cambiar de foto · Doble clic o rueda para zoom · Esc para cerrar',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: _mutedInk),
          ),
        ],
      ),
    );
  }
}

class _LightboxToolbarButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _LightboxToolbarButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        disabledForegroundColor: const Color(0xFF64748B),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.smBorder),
      ),
      icon: Icon(icon, size: 19),
    );
  }
}

class _LightboxNavButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _LightboxNavButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: enabled ? const Color(0xCC1E293B) : const Color(0x661E293B),
        shape: const CircleBorder(side: BorderSide(color: Color(0xFF475569))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              icon,
              size: 26,
              color: enabled ? Colors.white : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }
}
