import 'package:flutter/material.dart';

import 'design_icon.dart';
import 'design_tokens.dart';
import 'ui_language.dart';
import 'vivid.dart';

// Every window of the app: a colored top with its name, the content on the
// paper of the cards and one strong button at the end.

/// The color of what deletes or of what went wrong.
const coralTone = Tone(Color(0xffff5b4a), mtInk, Color(0xffe0402f));

/// The color of the window named [title]: coral when it takes something away,
/// otherwise always the same one for each name.
Tone dialogTone(BuildContext context, Widget? title) {
  final text = switch (title) {
    UiText(:final data) => data,
    Text(:final data) => data ?? '',
    _ => '',
  };
  if (RegExp(
    r'^(Excluir|Apagar|Remover|Limpar|Restaurar|Não foi|Delete|Remove|Disconnect|Clear|Discard|Descartar|Arquivar)',
  ).hasMatch(text)) {
    return coralTone;
  }
  var sum = 0;
  for (final unit in text.codeUnits) {
    sum = (sum * 31 + unit) & 0xffff;
  }
  return const [
    violetTone,
    limeTone,
    blueTone,
    amberTone,
    tealTone,
    roseTone,
    plumTone,
  ][sum % 7];
}

/// The theme of a window: the one of the app, whatever the card, the bar or
/// the colored page that opened it, with the fields and buttons of windows.
class DialogScope extends StatelessWidget {
  const DialogScope({super.key, required this.builder, this.deletes = false});
  final WidgetBuilder builder;
  final bool deletes;

  @override
  Widget build(BuildContext context) {
    // Follows a change of theme while it is open.
    final near = Theme.of(context);
    final navigator = Navigator.maybeOf(context, rootNavigator: true);
    final theme = dialogContentTheme(
      navigator == null ? near : Theme.of(navigator.context),
      deletes: deletes,
    );
    return Theme(
      data: theme,
      child: IconTheme(
        data: theme.iconTheme,
        child: IconButtonTheme(
          data: theme.iconButtonTheme,
          child: Builder(builder: builder),
        ),
      ),
    );
  }
}

/// Fields and buttons as they are inside a window.
ThemeData dialogContentTheme(ThemeData theme, {bool deletes = false}) {
  final colors = theme.colorScheme;
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: color, width: width),
      );
  const height = Size(0, 46);
  const inset = EdgeInsets.symmetric(horizontal: 22, vertical: 10);
  return theme.copyWith(
    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
      fillColor: colors.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
      border: border(colors.outlineVariant),
      enabledBorder: border(colors.outlineVariant),
      focusedBorder: border(colors.primary, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: deletes ? coralTone.paper : colors.onSurface,
        foregroundColor: deletes ? coralTone.ink : colors.surface,
        minimumSize: height,
        padding: inset,
      ).merge(theme.filledButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.onSurface,
        minimumSize: height,
        padding: inset,
        shape: const StadiumBorder(),
        side: BorderSide(color: colors.onSurface.withValues(alpha: .22)),
      ).merge(theme.textButtonTheme.style),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.onSurface,
        minimumSize: height,
        padding: inset,
        shape: const StadiumBorder(),
        side: BorderSide(color: colors.onSurface.withValues(alpha: .22)),
      ).merge(theme.outlinedButtonTheme.style),
    ),
  );
}

/// The colored top of a window or of a panel.
class DialogHeading extends StatelessWidget {
  const DialogHeading({
    super.key,
    required this.title,
    required this.tone,
    this.detail,
    this.onClose,
    this.closable = true,
    this.size = 28,
    this.closeTip = 'Fechar',
    this.leading,
  });

  /// Before the title, such as an arrow to go back.
  final Widget? leading;
  final String closeTip;
  final Widget title;
  final Widget? detail;
  final Tone tone;
  final bool closable;
  final double size;

  /// Closes the window when it is null.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final small = smallWindow(context);
    return ColoredBox(
    color: tone.paper,
    child: Padding(
      padding: small
          ? EdgeInsets.fromLTRB(leading == null ? 20 : 8, 14, 12, 14)
          : EdgeInsets.fromLTRB(leading == null ? 30 : 14, 24, 22, 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DefaultTextStyle.merge(
                    style: displayStyle(
                      small ? size * .75 : size,
                      color: tone.ink,
                      height: 1.1,
                    ),
                    // Long words don't fit a window with letters any bigger.
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Semantics(header: true, child: title),
                    ),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 6),
                    DefaultTextStyle.merge(
                      style: TextStyle(
                        fontFamily: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.fontFamily,
                        fontSize: 14.5,
                        height: 1.4,
                        letterSpacing: 0,
                        fontWeight: FontWeight.w400,
                        color: tone.ink,
                      ),
                      child: detail!,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (closable) ...[
            const SizedBox(width: 16),
            IconButton(
              tooltip: ui(context, closeTip),
              style: IconButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: tone.ink,
                minimumSize: const Size.square(42),
                maximumSize: const Size.square(42),
                side: BorderSide(color: tone.ink, width: 1.4),
              ),
              onPressed: onClose ?? () => Navigator.maybePop(context),
              icon: MtIcon(Icons.close, size: 19, color: tone.ink),
            ),
          ],
        ],
      ),
    ),
  );
  }
}

/// Little room for a window: its margins and its name get smaller.
bool smallWindow(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width < 520 || size.height < 560;
}

RoundedRectangleBorder dialogShape(BuildContext context) =>
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(34),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    );

/// An [AlertDialog] in the design of the app.
class MtDialog extends StatelessWidget {
  const MtDialog({
    super.key,
    required this.title,
    this.detail,
    this.content,
    this.actions,
    this.scrollable = false,
    this.closable = true,
    this.tone,
  });
  final Widget title;
  final Widget? detail, content;
  final List<Widget>? actions;
  final bool scrollable, closable;
  final Tone? tone;

  @override
  Widget build(BuildContext context) {
    final tone = this.tone ?? dialogTone(context, title);
    return DialogScope(
      deletes: identical(tone, coralTone),
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        clipBehavior: Clip.antiAlias,
        shape: dialogShape(context),
        insetPadding: EdgeInsets.all(smallWindow(context) ? 12 : 24),
        titlePadding: EdgeInsets.zero,
        contentPadding: smallWindow(context)
            ? const EdgeInsets.fromLTRB(20, 16, 20, 12)
            : const EdgeInsets.fromLTRB(30, 24, 30, 24),
        actionsPadding: smallWindow(context)
            ? const EdgeInsets.fromLTRB(20, 0, 20, 16)
            : const EdgeInsets.fromLTRB(30, 0, 30, 28),
        actionsOverflowButtonSpacing: 8,
        scrollable: scrollable,
        title: DialogHeading(
          title: title,
          detail: detail,
          tone: tone,
          closable: closable,
        ),
        content: content,
        actions: actions,
      ),
    );
  }
}

/// A [SimpleDialog], for a short list of choices, in the design of the app.
class MtChoices extends StatelessWidget {
  const MtChoices({
    super.key,
    required this.title,
    required this.children,
    this.tone,
  });
  final Widget title;
  final List<Widget> children;
  final Tone? tone;

  @override
  Widget build(BuildContext context) => DialogScope(
    builder: (context) => SimpleDialog(
      backgroundColor: Theme.of(context).cardColor,
      clipBehavior: Clip.antiAlias,
      shape: dialogShape(context),
      insetPadding: const EdgeInsets.all(24),
      titlePadding: EdgeInsets.zero,
      contentPadding: const EdgeInsets.fromLTRB(8, 14, 8, 20),
      title: DialogHeading(
        title: title,
        tone: tone ?? dialogTone(context, title),
      ),
      children: children,
    ),
  );
}

/// A short message over the page: what it is about in a circle, the text on
/// its color. [Notice.error] for what did not work.
class Notice extends SnackBar {
  Notice({
    super.key,
    required Widget content,
    super.duration,
    Tone tone = tealTone,
    IconData icon = Icons.check,
    String? action,
    IconData? actionIcon,
    Widget? picture,
    VoidCallback? onAction,
    String? dismiss,
    VoidCallback? onDismiss,
  }) : super(
         behavior: SnackBarBehavior.floating,
         backgroundColor: tone.paper,
         elevation: 8,
         width: 640,
         shape: const StadiumBorder(),
         padding: EdgeInsets.fromLTRB(12, 11, action == null ? 24 : 11, 11),
         content: Row(
           children: [
             picture ??
                 DecoratedBox(
                   decoration: BoxDecoration(
                     color: tone.ink,
                     shape: BoxShape.circle,
                   ),
                   child: SizedBox.square(
                     dimension: 40,
                     child: Center(
                       child: MtIcon(icon, size: 20, color: tone.paper),
                     ),
                   ),
                 ),
             const SizedBox(width: 14),
             Expanded(
               child: DefaultTextStyle.merge(
                 style: TextStyle(
                   fontSize: 14.5,
                   fontWeight: FontWeight.w600,
                   color: tone.ink,
                 ),
                 child: content,
               ),
             ),
             if (dismiss != null) ...[
               const SizedBox(width: 12),
               TextButton(
                 key: const ValueKey('notice.dismiss'),
                 style: TextButton.styleFrom(
                   foregroundColor: tone.ink,
                   minimumSize: const Size(0, 40),
                   padding: const EdgeInsets.symmetric(horizontal: 16),
                   shape: const StadiumBorder(),
                 ),
                 onPressed: onDismiss,
                 child: UiText(dismiss),
               ),
             ],
             if (action != null) ...[
               const SizedBox(width: 12),
               FilledButton(
                 key: const ValueKey('notice.action'),
                 style: FilledButton.styleFrom(
                   backgroundColor: tone.ink,
                   foregroundColor: tone.paper,
                   minimumSize: const Size(0, 40),
                   padding: const EdgeInsets.symmetric(horizontal: 20),
                   shape: const StadiumBorder(),
                 ),
                 onPressed: onAction,
                 child: actionIcon == null
                     ? UiText(action)
                     : Row(
                         mainAxisSize: MainAxisSize.min,
                         spacing: 8,
                         children: [
                           MtIcon(actionIcon, size: 20, color: tone.paper),
                           UiText(action),
                         ],
                       ),
               ),
             ],
           ],
         ),
       );

  Notice.error({Key? key, required Widget content})
    : this(
        key: key,
        content: content,
        tone: coralTone,
        icon: Icons.info_outline,
      );
}
