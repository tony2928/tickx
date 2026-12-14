import 'package:flutter/material.dart';
import 'package:tickx/models/ticket.dart';
import 'package:tickx/styles.dart';

/// Etiqueta legible en español para [DeviceType].
///
/// Usa [full] = `true` en vistas de detalle y formularios donde hay mayor ancho
/// disponible (por ejemplo, `Computadora de escritorio`).
String deviceTypeLabel(DeviceType type, {bool full = false}) {
  switch (type) {
    case DeviceType.laptop:
      return 'Laptop';
    case DeviceType.desktop:
      return full ? 'Computadora de escritorio' : 'Computadora';
    case DeviceType.phone:
      return 'Celular';
    case DeviceType.tablet:
      return 'Tablet';
    case DeviceType.other:
      return 'Otro';
  }
}

/// Ícono estándar de Material para representar [DeviceType].
IconData deviceTypeIcon(DeviceType type) {
  switch (type) {
    case DeviceType.laptop:
      return Icons.laptop_mac_rounded;
    case DeviceType.desktop:
      return Icons.desktop_windows_rounded;
    case DeviceType.phone:
      return Icons.smartphone_rounded;
    case DeviceType.tablet:
      return Icons.tablet_mac_rounded;
    case DeviceType.other:
      return Icons.devices_other_rounded;
  }
}

/// Etiqueta legible en español para [RepairStatus].
String statusLabel(RepairStatus status, {bool titleCase = false}) {
  switch (status) {
    case RepairStatus.received:
      return 'Recibido';
    case RepairStatus.inProgress:
      return titleCase ? 'En Reparación' : 'En reparación';
    case RepairStatus.waitingForParts:
      return titleCase ? 'Esperando Piezas' : 'Esperando piezas';
    case RepairStatus.ready:
      return titleCase ? 'Listo para Entregar' : 'Listo para entregar';
    case RepairStatus.delivered:
      return 'Entregado';
  }
}

/// Estilo semántico inmutable para renderizar estados de reparación.
@immutable
class StatusStyle {
  final Color background;
  final Color foreground;
  final Color border;
  final Color dot;
  final IconData icon;

  const StatusStyle({
    required this.background,
    required this.foreground,
    required this.border,
    required this.dot,
    required this.icon,
  });
}

/// Resuelve los tokens cromáticos e ícono correspondientes a [status].
StatusStyle statusStyleFor(RepairStatus status) {
  switch (status) {
    case RepairStatus.received:
      return const StatusStyle(
        background: AppColors.warningSoft,
        foreground: AppColors.warningInk,
        border: AppColors.warningBorder,
        dot: AppColors.warning,
        icon: Icons.inbox_rounded,
      );
    case RepairStatus.inProgress:
      return const StatusStyle(
        background: AppColors.primarySoft,
        foreground: AppColors.primaryInk,
        border: AppColors.primaryBorder,
        dot: AppColors.primary,
        icon: Icons.build_rounded,
      );
    case RepairStatus.waitingForParts:
      return const StatusStyle(
        background: AppColors.dangerSoft,
        foreground: AppColors.dangerInk,
        border: AppColors.dangerBorder,
        dot: AppColors.danger,
        icon: Icons.hourglass_top_rounded,
      );
    case RepairStatus.ready:
      return const StatusStyle(
        background: AppColors.successSoft,
        foreground: AppColors.successInk,
        border: AppColors.successBorder,
        dot: AppColors.success,
        icon: Icons.check_circle_rounded,
      );
    case RepairStatus.delivered:
      return const StatusStyle(
        background: AppColors.neutralSoft,
        foreground: AppColors.neutralInk,
        border: AppColors.neutralBorder,
        dot: AppColors.inkMuted,
        icon: Icons.inventory_2_rounded,
      );
  }
}

/// Pastilla compacta con punto o ícono semántico para mostrar [RepairStatus].
class StatusBadge extends StatelessWidget {
  final RepairStatus status;
  final bool compact;
  final bool showIcon;
  final bool titleCase;

  const StatusBadge({
    super.key,
    required this.status,
    this.compact = false,
    this.showIcon = false,
    this.titleCase = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = statusStyleFor(status);
    final label = statusLabel(status, titleCase: titleCase);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: AppRadii.pillBorder,
        border: Border.all(color: style.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon)
            Icon(style.icon, size: compact ? 12 : 14, color: style.dot)
          else
            Container(
              width: compact ? 6 : 7,
              height: compact ? 6 : 7,
              decoration: BoxDecoration(
                color: style.dot,
                shape: BoxShape.circle,
              ),
            ),
          SizedBox(width: compact ? 5 : 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 11.5 : 12.5,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: style.foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Insignia cuadrada redondeada con el ícono de [DeviceType] y fondo suave.
class DeviceAvatar extends StatelessWidget {
  final DeviceType deviceType;
  final double size;
  final bool selected;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final double? borderRadius;

  const DeviceAvatar({
    super.key,
    required this.deviceType,
    this.size = 40,
    this.selected = false,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final bg =
        backgroundColor ??
        (selected ? AppColors.primary : AppColors.primarySoft);
    final fg = foregroundColor ?? (selected ? Colors.white : AppColors.primary);
    final border =
        borderColor ?? (selected ? AppColors.primary : AppColors.primaryBorder);
    final radius = borderRadius != null
        ? BorderRadius.circular(borderRadius!)
        : AppRadii.mdBorder;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.all(color: border),
      ),
      alignment: Alignment.center,
      child: Icon(deviceTypeIcon(deviceType), size: size * 0.5, color: fg),
    );
  }
}

/// Etiqueta compacta con ícono y nombre legible del [DeviceType].
class DeviceBadge extends StatelessWidget {
  final DeviceType deviceType;
  final bool fullLabel;
  final bool compact;

  const DeviceBadge({
    super.key,
    required this.deviceType,
    this.fullLabel = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: AppColors.canvasSubtle,
        borderRadius: AppRadii.smBorder,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            deviceTypeIcon(deviceType),
            size: compact ? 13 : 15,
            color: AppColors.inkSecondary,
          ),
          SizedBox(width: compact ? 5 : 6),
          Flexible(
            child: Text(
              deviceTypeLabel(deviceType, full: fullLabel),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 11.5 : 12.5,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: AppColors.inkPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Encabezado de sección reutilizable con ícono, título, subtítulo y acción opcional.
class SectionHeader extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final Color? iconBorderColor;

  const SectionHeader({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.only(bottom: AppSpacing.sm),
    this.iconColor,
    this.iconBackgroundColor,
    this.iconBorderColor,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final resolvedIconColor = iconColor ?? AppColors.primary;
    final resolvedBgColor = iconBackgroundColor ?? AppColors.primarySoft;
    final resolvedBorderColor =
        iconBorderColor ??
        (iconBackgroundColor == null
            ? AppColors.primaryBorder
            : resolvedIconColor.withValues(alpha: 0.25));

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: resolvedBgColor,
                borderRadius: AppRadii.smBorder,
                border: Border.all(color: resolvedBorderColor),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 16, color: resolvedIconColor),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkPrimary,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Contenedor elevado con borde de 1 px, radio y relleno consistentes.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final double borderRadius;
  final List<BoxShadow>? shadows;
  final VoidCallback? onTap;
  final Clip clipBehavior;

  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.cardPadding,
    this.margin,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1.0,
    this.borderRadius = AppRadii.lg,
    this.shadows,
    this.onTap,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final effectivePadding = padding;

    Widget content = effectivePadding != null
        ? Padding(padding: effectivePadding, child: child)
        : child;

    if (onTap != null) {
      content = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          hoverColor: AppColors.surfaceHover,
          onTap: onTap,
          child: content,
        ),
      );
    }

    return Container(
      margin: margin,
      clipBehavior: clipBehavior,
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.surface,
        borderRadius: radius,
        border: Border.all(
          color: borderColor ?? AppColors.border,
          width: borderWidth,
        ),
        boxShadow: shadows ?? AppShadows.subtle,
      ),
      child: content,
    );
  }
}

/// Vista vacía o de estado neutro para paneles de escritorio.
class EmptyStateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final Color? accentColor;
  final Color? accentBackground;
  final Color? accentBorderColor;
  final EdgeInsetsGeometry padding;

  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.accentColor,
    this.accentBackground,
    this.accentBorderColor,
    this.padding = const EdgeInsets.all(AppSpacing.xl),
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final fg = accentColor ?? AppColors.primary;
    final bg = accentBackground ?? AppColors.primarySoft;
    final border = accentBorderColor ?? AppColors.primaryBorder;

    return Center(
      child: Padding(
        padding: padding,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: AppRadii.xlBorder,
                  border: Border.all(color: border),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 28, color: fg),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(
                  color: AppColors.inkPrimary,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.inkSecondary,
                  ),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  onPressed: onAction,
                  icon: Icon(actionIcon ?? Icons.add_rounded),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
