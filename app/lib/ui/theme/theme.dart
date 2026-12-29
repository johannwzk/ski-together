import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'colors.dart';

const _tabular = [FontFeature.tabularFigures()];

/// Text styles beyond Material's roles. Digits are condensed like on lift
/// signs, so that large numbers fit next to each other.
abstract final class SkiText {
  static TextStyle digits(double size, {Color? color}) => TextStyle(
    fontFamily: 'BarlowSemiCondensed',
    fontSize: size,
    height: 1,
    fontWeight: FontWeight.w600,
    fontFeatures: _tabular,
    color: color,
  );
}

/// The signs in the bars of the system, readable on a background of this [brightness].
SystemUiOverlayStyle systemBars(Brightness brightness) {
  final signs = brightness == Brightness.dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: brightness,
    statusBarIconBrightness: signs,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: signs,
    systemNavigationBarContrastEnforced: false,
  );
}

ThemeData skiTheme(Brightness brightness) =>
    _theme(brightness, brightness == Brightness.dark ? SkiColors.dark : SkiColors.light);

final _headerThemes = {
  for (final c in [SkiColors.light, SkiColors.dark]) c.header: _theme(Brightness.dark, c.onHeader),
};

/// A block in the colour of the headers, with everything on it dressed for that.
class HeaderBlock extends StatelessWidget {
  const HeaderBlock({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: _headerThemes[context.colors.header]!,
    child: AnnotatedRegion(
      value: systemBars(Brightness.dark),
      child: ColoredBox(color: context.colors.header, child: child),
    ),
  );
}

ThemeData _theme(Brightness brightness, SkiColors c) {
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.ink,
    onPrimary: c.surface,
    secondary: SkiColors.go,
    onSecondary: SkiColors.onGo,
    error: c.danger,
    onError: c.surface,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.soft,
    outline: c.soft,
    outlineVariant: c.line,
    surfaceContainerLowest: c.surface,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.sunken,
    secondaryContainer: c.sunken,
    onSecondaryContainer: c.ink,
  );
  TextStyle t(double size, FontWeight w, {Color? color, double height = 1.3}) => TextStyle(
    fontSize: size,
    fontWeight: w,
    color: color ?? c.ink,
    height: height,
    letterSpacing: 0,
    fontFeatures: _tabular,
  );
  final text = TextTheme(
    displaySmall: t(34, FontWeight.w700, height: 1.1),
    headlineMedium: t(28, FontWeight.w700, height: 1.15),
    headlineSmall: t(24, FontWeight.w700, height: 1.2),
    titleLarge: t(21, FontWeight.w600, height: 1.2),
    titleMedium: t(18, FontWeight.w600, height: 1.25),
    titleSmall: t(16, FontWeight.w600),
    bodyLarge: t(17, FontWeight.w400),
    bodyMedium: t(16, FontWeight.w400),
    bodySmall: t(14, FontWeight.w500, color: c.soft),
    labelLarge: t(17, FontWeight.w600, height: 1.2),
    labelMedium: t(14, FontWeight.w500, color: c.soft),
    labelSmall: t(13, FontWeight.w500, color: c.soft),
  );
  const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14)));
  const buttonSize = Size(64, 56);
  const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 12);
  return ThemeData(
    brightness: brightness,
    fontFamily: 'Barlow',
    colorScheme: scheme,
    scaffoldBackgroundColor: c.page,
    canvasColor: c.surface,
    textTheme: text,
    extensions: [c],
    splashFactory: InkRipple.splashFactory,
    dividerTheme: DividerThemeData(color: c.line, space: 1, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: c.header,
      foregroundColor: Colors.white,
      systemOverlayStyle: systemBars(Brightness.dark),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 64,
      titleTextStyle: text.headlineSmall!.copyWith(fontFamily: 'Barlow', color: Colors.white),
      iconTheme: const IconThemeData(color: Colors.white, size: 26),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        padding: buttonPadding,
        shape: shape,
        textStyle: text.labelLarge!.copyWith(fontFamily: 'Barlow'),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        padding: buttonPadding,
        shape: shape,
        foregroundColor: c.ink,
        side: BorderSide(color: c.soft, width: 1.5),
        textStyle: text.labelLarge!.copyWith(fontFamily: 'Barlow'),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 52),
        foregroundColor: c.ink,
        shape: shape,
        textStyle: text.labelLarge!.copyWith(fontFamily: 'Barlow'),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(52, 52), foregroundColor: c.ink),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      floatingLabelBehavior: FloatingLabelBehavior.never,
      fillColor: c.sunken,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      labelStyle: text.bodyMedium!.copyWith(color: c.soft),
      hintStyle: text.bodyLarge!.copyWith(color: c.soft),
      errorStyle: text.bodySmall!.copyWith(color: c.danger),
      errorMaxLines: 3,
      helperStyle: text.bodySmall,
      helperMaxLines: 3,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: c.ink, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: c.header,
      height: 72,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 26,
          color: s.contains(WidgetState.selected) ? Colors.white : c.soft,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Barlow',
          fontSize: 14,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? c.ink : c.soft,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: const Color(0x99000000),
      showDragHandle: true,
      dragHandleColor: c.soft,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
      titleTextStyle: text.titleLarge!.copyWith(fontFamily: 'Barlow'),
      contentTextStyle: text.bodyLarge!.copyWith(fontFamily: 'Barlow'),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.ink,
      contentTextStyle: text.bodyLarge!.copyWith(color: c.surface, fontFamily: 'Barlow'),
      actionTextColor: c.surface,
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.surface : c.soft,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.ink : c.sunken,
      ),
      trackOutlineColor: WidgetStatePropertyAll(c.soft),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 16, horizontal: 8)),
        textStyle: WidgetStatePropertyAll(text.titleSmall!.copyWith(fontFamily: 'Barlow')),
        side: WidgetStatePropertyAll(BorderSide(color: c.line, width: 1.5)),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.ink : c.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.surface : c.ink,
        ),
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      iconColor: c.ink,
      titleTextStyle: text.titleSmall!.copyWith(fontFamily: 'Barlow'),
      subtitleTextStyle: text.bodySmall!.copyWith(fontFamily: 'Barlow'),
      minTileHeight: 60,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.ink),
  );
}
