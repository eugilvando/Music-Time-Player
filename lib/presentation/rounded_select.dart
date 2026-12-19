import 'package:flutter/material.dart';

/// Pill surface shared by native dropdown selectors, matching the input theme.
class RoundedSelect extends StatelessWidget {
  const RoundedSelect({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          // Dropdowns take titleMedium, which is bold here; the design uses
          // regular 14 px text in these fields.
          child: Theme(
            data: theme.copyWith(
              textTheme: theme.textTheme.copyWith(
                titleMedium: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            child: DropdownButtonHideUnderline(child: child),
          ),
        ),
      ),
    );
  }
}
