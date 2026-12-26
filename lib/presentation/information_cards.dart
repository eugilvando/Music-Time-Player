import 'design_tokens.dart';
import 'ui_language.dart';
import 'vivid.dart';

import 'package:flutter/material.dart';

class InformationCards extends StatelessWidget {
  const InformationCards({super.key, required this.values});
  final Map<String, String> values;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => OwnPlace(child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: constraints.maxWidth.clamp(640.0, double.infinity),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (i, item) in values.entries.indexed)
              SizedBox(
                width:
                    (constraints.maxWidth.clamp(640.0, double.infinity) - 36) /
                    4,
                child: Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  color: toneAt(context, i + 1).paper,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: displayStyle(
                            30,
                            color: toneAt(context, i + 1).ink,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Tooltip(
                          message: ui(context, item.key),
                          child: UiText(
                            item.key,
                            style: TextStyle(
                              fontSize: 13,
                              color: toneAt(context, i + 1).ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    )),
  );
}
