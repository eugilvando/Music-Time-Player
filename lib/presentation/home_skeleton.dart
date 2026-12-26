import 'package:flutter/material.dart';

import 'page_wait.dart';

/// Home while the library loads.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) => PageWait(
    key: const ValueKey('home.skeleton'),
    label: Localizations.localeOf(context).languageCode == 'pt'
        ? 'Carregando início'
        : 'Loading Home',
    shape: LayoutBuilder(
      builder: (context, size) => ListView(
        padding: const EdgeInsets.symmetric(vertical: 24),
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: WaitBlock(32, width: 300),
          ),
          const SizedBox(height: 12),
          const Align(
            alignment: Alignment.centerLeft,
            child: WaitBlock(16, width: 180),
          ),
          for (var section = 0; section < 3; section++) ...[
            const SizedBox(height: 40),
            const Align(
              alignment: Alignment.centerLeft,
              child: WaitBlock(24, width: 180),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                for (var i = 0; i < (size.maxWidth >= 640 ? 4 : 2); i++)
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: 16),
                      child: Column(
                        children: [
                          WaitBlock(150, radius: 26),
                          SizedBox(height: 10),
                          WaitBlock(14),
                          SizedBox(height: 6),
                          WaitBlock(10),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

/// The cards of a page of the library, while its list is prepared.
class GroupsSkeleton extends StatelessWidget {
  const GroupsSkeleton({super.key, this.tall = true});
  final bool tall;
  @override
  Widget build(BuildContext context) => PageWait.cards(
    key: const ValueKey('groups.skeleton'),
    tall: tall,
  );
}
