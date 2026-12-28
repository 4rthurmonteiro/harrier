import 'package:harrier_sources/harrier_sources.dart';
import 'package:harrier_store/harrier_store.dart';
import 'package:material_ui/material_ui.dart';

import 'open_link.dart';
import 'opportunities_page.dart';
import 'overview_page.dart';

/// The app's pages, switched from a navigation rail.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store, required this.cutoffScore, required this.openLink});

  final OpportunityStore store;
  final int cutoffScore;
  final OpenLink openLink;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final AppLifecycleListener _lifecycle;
  late Map<String, String> _names = _readNames();
  int _page = 0;

  /// Goes up when the history may have changed, so the pages read it again.
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    // The CLI may have run while the window was in the background.
    _lifecycle = AppLifecycleListener(onResume: _reload);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Map<String, String> _readNames() => sourceNames(widget.store.sourceRuns().keys);

  void _reload() => setState(() {
    _names = _readNames();
    _revision++;
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Row(
        children: [
          NavigationRail(
            selectedIndex: _page,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (page) {
              _page = page;
              _reload();
            },
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.work_outline),
                selectedIcon: Icon(Icons.work),
                label: Text('Opportunities'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.insights_outlined),
                selectedIcon: Icon(Icons.insights),
                label: Text('Overview'),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: IndexedStack(
              index: _page,
              children: [
                OpportunitiesPage(
                  store: widget.store,
                  sourceNames: _names,
                  cutoffScore: widget.cutoffScore,
                  openLink: widget.openLink,
                  revision: _revision,
                  onReload: _reload,
                ),
                OverviewPage(
                  store: widget.store,
                  sourceNames: _names,
                  cutoffScore: widget.cutoffScore,
                  revision: _revision,
                  onReload: _reload,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
