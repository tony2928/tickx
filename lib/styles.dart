import 'package:flutter/material.dart';

/// Paleta cromática de TickX: escritorio luminoso para papelería y taller.
///
/// Prioriza superficies limpias en alabastro/blanco, bordes sutiles de 1 px,
/// tinta pizarra de alto contraste y acento cobalto técnico.
abstract final class AppColors {
  // Lienzo y superficies
  static const Color canvas = Color(0xFFF5F7FA);
  static const Color canvasSubtle = Color(0xFFEDF1F7);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF8FAFC);
  static const Color surfaceHover = Color(0xFFF1F5F9);
  static const Color surfaceSelected = Color(0xFFEEF4FF);

  // Tinta y jerarquía tipográfica
  static const Color inkPrimary = Color(0xFF0F172A);
  static const Color inkSecondary = Color(0xFF475569);
  static const Color inkMuted = Color(0xFF64748B);
  static const Color inkSubtle = Color(0xFF94A3B8);

  // Bordes y divisores (hairlines de 1 px)
  static const Color border = Color(0xFFE2E8F0);
  static const Color borderStrong = Color(0xFFCBD5E1);
  static const Color divider = Color(0xFFE2E8F0);

  // Acento principal del taller (cobalto / índigo)
  static const Color primary = Color(0xFF1D4ED8);
  static const Color primaryHover = Color(0xFF1E40AF);
  static const Color primarySoft = Color(0xFFEFF4FF);
  static const Color primaryBorder = Color(0xFFBFDBFE);
  static const Color primaryInk = Color(0xFF1E3A8A);

  static const Color secondary = Color(0xFF4338CA);
  static const Color secondarySoft = Color(0xFFEEF2FF);
  static const Color secondaryBorder = Color(0xFFC7D2FE);

  // Semánticos
  static const Color success = Color(0xFF15803D);
  static const Color successSoft = Color(0xFFECFDF3);
  static const Color successBorder = Color(0xFFA7F3D0);
  static const Color successInk = Color(0xFF14532D);

  static const Color warning = Color(0xFFB45309);
  static const Color warningSoft = Color(0xFFFFFBEB);
  static const Color warningBorder = Color(0xFFFDE68A);
  static const Color warningInk = Color(0xFF78350F);

  static const Color info = Color(0xFF0369A1);
  static const Color infoSoft = Color(0xFFF0F9FF);
  static const Color infoBorder = Color(0xFFBAE6FD);
  static const Color infoInk = Color(0xFF0C4A6E);

  static const Color danger = Color(0xFFBE123C);
  static const Color dangerSoft = Color(0xFFFEF2F2);
  static const Color dangerBorder = Color(0xFFFECACA);
  static const Color dangerInk = Color(0xFF7F1D1D);

  static const Color neutralSoft = Color(0xFFF1F5F9);
  static const Color neutralBorder = Color(0xFFCBD5E1);
  static const Color neutralInk = Color(0xFF334155);
}

/// Radios de esquina consistentes para la interfaz de escritorio.
abstract final class AppRadii {
  static const double xs = 6.0;
  static const double sm = 8.0;
  static const double md = 10.0;
  static const double lg = 12.0;
  static const double xl = 16.0;
  static const double pill = 999.0;

  static const BorderRadius xsBorder = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius smBorder = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdBorder = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgBorder = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius xlBorder = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius pillBorder = BorderRadius.all(
    Radius.circular(pill),
  );
}

/// Escala de espaciado y medidas base de diseño.
abstract final class AppSpacing {
  static const double xxs = 4.0;
  static const double xs = 8.0;
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double lg = 20.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;

  static const double paneGap = 16.0;
  static const double listPaneWidth = 360.0;

  static const EdgeInsets shellPadding = EdgeInsets.all(md);
  static const EdgeInsets panelPadding = EdgeInsets.all(xl);
  static const EdgeInsets cardPadding = EdgeInsets.all(md);
  static const EdgeInsets compactCardPadding = EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 12,
  );
}

/// Elevaciones mínimas; la jerarquía principal se resuelve con bordes de 1 px.
abstract final class AppShadows {
  static const List<BoxShadow> none = <BoxShadow>[];

  static const List<BoxShadow> subtle = <BoxShadow>[
    BoxShadow(color: Color(0x080F172A), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> card = <BoxShadow>[
    BoxShadow(color: Color(0x0A0F172A), blurRadius: 12, offset: Offset(0, 3)),
    BoxShadow(color: Color(0x050F172A), blurRadius: 2, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> floating = <BoxShadow>[
    BoxShadow(color: Color(0x140F172A), blurRadius: 20, offset: Offset(0, 8)),
  ];
}

/// Escala tipográfica optimizada para escritorio con soporte tabular numérico.
abstract final class AppTypography {
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static const TextStyle ticketId = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    height: 1.35,
    color: AppColors.inkSecondary,
    fontFeatures: tabularFigures,
  );

  static const TextStyle tabularBody = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w400,
    height: 1.45,
    color: AppColors.inkPrimary,
    fontFeatures: tabularFigures,
  );

  static const TextStyle tabularMeta = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: AppColors.inkMuted,
    fontFeatures: tabularFigures,
  );

  static const TextStyle sectionEyebrow = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5,
    height: 1.3,
    color: AppColors.inkMuted,
  );

  static const TextTheme textTheme = TextTheme(
    headlineMedium: TextStyle(
      fontSize: 24,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      height: 1.25,
      color: AppColors.inkPrimary,
      fontFeatures: tabularFigures,
    ),
    headlineSmall: TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
      height: 1.3,
      color: AppColors.inkPrimary,
      fontFeatures: tabularFigures,
    ),
    titleLarge: TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
      height: 1.35,
      color: AppColors.inkPrimary,
    ),
    titleMedium: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.1,
      height: 1.35,
      color: AppColors.inkPrimary,
    ),
    titleSmall: TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      height: 1.35,
      color: AppColors.inkSecondary,
    ),
    bodyLarge: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      height: 1.5,
      color: AppColors.inkPrimary,
    ),
    bodyMedium: TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: AppColors.inkPrimary,
    ),
    bodySmall: TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      height: 1.4,
      color: AppColors.inkSecondary,
      fontFeatures: tabularFigures,
    ),
    labelLarge: TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: AppColors.inkPrimary,
    ),
    labelMedium: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
      height: 1.25,
      color: AppColors.inkSecondary,
      fontFeatures: tabularFigures,
    ),
    labelSmall: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.25,
      height: 1.25,
      color: AppColors.inkMuted,
      fontFeatures: tabularFigures,
    ),
  );
}

final ThemeData appTheme = _buildAppTheme();

ThemeData _buildAppTheme() {
  const colorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.primary,
    onPrimary: Colors.white,
    primaryContainer: AppColors.primarySoft,
    onPrimaryContainer: AppColors.primaryInk,
    secondary: AppColors.secondary,
    onSecondary: Colors.white,
    secondaryContainer: AppColors.secondarySoft,
    onSecondaryContainer: AppColors.inkPrimary,
    tertiary: AppColors.info,
    onTertiary: Colors.white,
    tertiaryContainer: AppColors.infoSoft,
    onTertiaryContainer: AppColors.infoInk,
    error: AppColors.danger,
    onError: Colors.white,
    errorContainer: AppColors.dangerSoft,
    onErrorContainer: AppColors.dangerInk,
    surface: AppColors.surface,
    onSurface: AppColors.inkPrimary,
    surfaceContainerLowest: AppColors.surface,
    surfaceContainerLow: AppColors.surfaceMuted,
    surfaceContainer: AppColors.canvas,
    surfaceContainerHigh: AppColors.canvasSubtle,
    surfaceContainerHighest: AppColors.border,
    onSurfaceVariant: AppColors.inkSecondary,
    outline: AppColors.borderStrong,
    outlineVariant: AppColors.border,
    shadow: Color(0x140F172A),
    scrim: Color(0x520F172A),
    inverseSurface: AppColors.inkPrimary,
    onInverseSurface: Colors.white,
    inversePrimary: Color(0xFF93C5FD),
    surfaceTint: Colors.transparent,
  );

  final inputBorder = OutlineInputBorder(
    borderRadius: AppRadii.mdBorder,
    borderSide: const BorderSide(color: AppColors.borderStrong),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    visualDensity: VisualDensity.standard,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AppColors.canvas,
    canvasColor: AppColors.surface,
    textTheme: AppTypography.textTheme,
    iconTheme: const IconThemeData(color: AppColors.inkSecondary),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.primary,
      selectionColor: AppColors.primaryBorder,
      selectionHandleColor: AppColors.primary,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primary,
      linearTrackColor: AppColors.primarySoft,
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 60,
      titleSpacing: AppSpacing.md,
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.inkPrimary,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.divider,
      thickness: 1,
      space: 1,
    ),
    cardTheme: const CardThemeData(
      elevation: 0,
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.lgBorder,
        side: BorderSide(color: AppColors.border),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: AppColors.inkSecondary,
      textColor: AppColors.inkPrimary,
      contentPadding: EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xxs,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        elevation: 0,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.canvasSubtle,
        disabledForegroundColor: AppColors.inkSubtle,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        minimumSize: const Size(0, 40),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.mdBorder),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        elevation: 0,
        foregroundColor: AppColors.inkPrimary,
        backgroundColor: AppColors.surface,
        disabledForegroundColor: AppColors.inkSubtle,
        side: const BorderSide(color: AppColors.borderStrong),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        minimumSize: const Size(0, 40),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.mdBorder),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.inkSecondary,
        disabledForegroundColor: AppColors.inkSubtle,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        minimumSize: const Size(0, 38),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.mdBorder),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: AppColors.inkSecondary,
        disabledForegroundColor: AppColors.inkSubtle,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.mdBorder),
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: AppColors.canvasSubtle,
      selectedColor: AppColors.primarySoft,
      disabledColor: AppColors.canvasSubtle,
      surfaceTintColor: Colors.transparent,
      side: BorderSide(color: AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: AppRadii.pillBorder),
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      checkmarkColor: AppColors.primary,
    ),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 350),
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.inkPrimary,
        borderRadius: AppRadii.smBorder,
      ),
      textStyle: TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadii.xlBorder,
        side: BorderSide(color: AppColors.border),
      ),
      titleTextStyle: AppTypography.textTheme.titleLarge,
      contentTextStyle: AppTypography.textTheme.bodyMedium,
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shadowColor: Color(0x180F172A),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.lgBorder,
        side: BorderSide(color: AppColors.border),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      radius: const Radius.circular(AppRadii.pill),
      thickness: const WidgetStatePropertyAll<double>(7),
      crossAxisMargin: 2,
      mainAxisMargin: 4,
      thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.dragged)) {
          return AppColors.inkMuted;
        }
        if (states.contains(WidgetState.hovered)) {
          return AppColors.inkSubtle;
        }
        return AppColors.borderStrong;
      }),
      trackColor: const WidgetStatePropertyAll<Color?>(Colors.transparent),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: false,
      filled: true,
      fillColor: AppColors.surfaceMuted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      prefixIconColor: AppColors.inkMuted,
      suffixIconColor: AppColors.inkMuted,
      labelStyle: const TextStyle(
        color: AppColors.inkSecondary,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
      ),
      floatingLabelStyle: const TextStyle(
        color: AppColors.primary,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: const TextStyle(color: AppColors.inkSubtle, fontSize: 13.5),
      errorStyle: const TextStyle(
        color: AppColors.danger,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      border: inputBorder,
      enabledBorder: inputBorder,
      disabledBorder: OutlineInputBorder(
        borderRadius: AppRadii.mdBorder,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadii.mdBorder,
        borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: AppRadii.mdBorder,
        borderSide: const BorderSide(color: AppColors.danger, width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: AppRadii.mdBorder,
        borderSide: const BorderSide(color: AppColors.danger, width: 1.8),
      ),
    ),
  );
}
