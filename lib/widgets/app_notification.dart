import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tickx/styles.dart';

enum AppNotificationType { info, success, warning, error }

class AppNotification {
  static OverlayEntry? _currentEntry;
  static Timer? _dismissTimer;

  static void show(
    BuildContext context, {
    required String message,
    AppNotificationType type = AppNotificationType.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    _dismissCurrent();

    final overlay = Overlay.maybeOf(context);
    if (overlay == null) {
      return;
    }

    final visual = _visualFor(type);

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => _DesktopNotificationWidget(
        message: message,
        visual: visual,
        onDismiss: () {
          if (_currentEntry == entry) {
            _dismissCurrent();
          } else {
            entry.remove();
          }
        },
      ),
    );

    _currentEntry = entry;
    overlay.insert(entry);

    _dismissTimer = Timer(duration, _dismissCurrent);
  }

  static void _dismissCurrent() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    _currentEntry?.remove();
    _currentEntry = null;
  }

  static _NotificationVisual _visualFor(AppNotificationType type) {
    switch (type) {
      case AppNotificationType.success:
        return const _NotificationVisual(
          accent: AppColors.success,
          badgeBackground: AppColors.successSoft,
          border: AppColors.successBorder,
          icon: Icons.check_circle_rounded,
        );
      case AppNotificationType.warning:
        return const _NotificationVisual(
          accent: AppColors.warning,
          badgeBackground: AppColors.warningSoft,
          border: AppColors.warningBorder,
          icon: Icons.warning_amber_rounded,
        );
      case AppNotificationType.error:
        return const _NotificationVisual(
          accent: AppColors.danger,
          badgeBackground: AppColors.dangerSoft,
          border: AppColors.dangerBorder,
          icon: Icons.error_rounded,
        );
      case AppNotificationType.info:
        return const _NotificationVisual(
          accent: AppColors.info,
          badgeBackground: AppColors.infoSoft,
          border: AppColors.infoBorder,
          icon: Icons.info_rounded,
        );
    }
  }
}

class _DesktopNotificationWidget extends StatefulWidget {
  final String message;
  final _NotificationVisual visual;
  final VoidCallback onDismiss;

  const _DesktopNotificationWidget({
    required this.message,
    required this.visual,
    required this.onDismiss,
  });

  @override
  State<_DesktopNotificationWidget> createState() =>
      _DesktopNotificationWidgetState();
}

class _DesktopNotificationWidgetState extends State<_DesktopNotificationWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _offsetAnimation;
  late final Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _offsetAnimation = Tween<Offset>(
      begin: const Offset(0.15, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _opacityAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.maybePaddingOf(context)?.top ?? 0;

    return Positioned(
      top: topPadding + AppSpacing.md,
      right: AppSpacing.lg,
      child: Material(
        type: MaterialType.transparency,
        child: SlideTransition(
          position: _offsetAnimation,
          child: FadeTransition(
            opacity: _opacityAnimation,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadii.lgBorder,
                  border: Border.all(color: widget.visual.border),
                  boxShadow: AppShadows.floating,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: widget.visual.badgeBackground,
                        borderRadius: AppRadii.smBorder,
                        border: Border.all(color: widget.visual.border),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        widget.visual.icon,
                        color: widget.visual.accent,
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 30),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: 1.0,
                          child: Text(
                            widget.message,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                              color: AppColors.inkPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    IconButton(
                      onPressed: widget.onDismiss,
                      tooltip: 'Cerrar',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        foregroundColor: AppColors.inkMuted,
                        hoverColor: AppColors.surfaceHover,
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadii.smBorder,
                        ),
                      ),
                      icon: const Icon(Icons.close_rounded, size: 16),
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
}

@immutable
class _NotificationVisual {
  final Color accent;
  final Color badgeBackground;
  final Color border;
  final IconData icon;

  const _NotificationVisual({
    required this.accent,
    required this.badgeBackground,
    required this.border,
    required this.icon,
  });
}
