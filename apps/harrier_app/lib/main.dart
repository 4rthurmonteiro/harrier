import 'dart:io';

import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_store/harrier_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'src/home_shell.dart';
import 'src/open_link.dart';

/// Opens the history the CLI writes to. Pass `--db=<path>` for another one.
void main(List<String> args) {
  final home = harrierHome(Platform.environment);
  final option = args.where((arg) => arg.startsWith('--db=')).firstOrNull;
  final database = option?.substring('--db='.length) ?? databasePathIn(home);
  runApp(HarrierApp(databasePath: database, cutoffScore: cutoffIn(p.join(home, 'criteria.yaml'))));
}

/// The cutoff score in the criteria file at [path], or the default one when
/// the file is missing or has a mistake: the CLI is where mistakes are explained.
int cutoffIn(String path) {
  try {
    return Criteria.parse(File(path).readAsStringSync()).cutoffScore;
  } on Exception {
    return defaultCutoffScore;
  }
}

/// The Harrier desktop app. It reads the same history as the CLI, through harrier_store.
class HarrierApp extends StatelessWidget {
  const HarrierApp({
    super.key,
    required this.databasePath,
    this.cutoffScore = defaultCutoffScore,
    this.store,
    this.openLink = openInBrowser,
  });

  final String databasePath;

  /// Items scored below this are not emailed.
  final int cutoffScore;

  /// An already open history, for tests.
  final OpportunityStore? store;

  final OpenLink openLink;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF3D7A55); // the green of the logo
    return MaterialApp(
      title: 'Harrier',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed)),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
      ),
      home: store == null ? _DatabaseGate(app: this) : _home(store!),
    );
  }

  Widget _home(OpportunityStore store) => HomeShell(store: store, cutoffScore: cutoffScore, openLink: openLink);
}

/// Shows setup help until the history exists, then the app's pages.
class _DatabaseGate extends StatefulWidget {
  const _DatabaseGate({required this.app});

  final HarrierApp app;

  @override
  State<_DatabaseGate> createState() => _DatabaseGateState();
}

class _DatabaseGateState extends State<_DatabaseGate> {
  OpportunityStore? _store;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  void _open() {
    if (!File(widget.app.databasePath).existsSync()) return;
    try {
      _store = OpportunityStore.open(widget.app.databasePath);
    } on Object catch (error) {
      _error = '$error';
    }
  }

  @override
  void dispose() {
    _store?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store != null) return widget.app._home(store);
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Harrier', style: theme.textTheme.displaySmall),
              const SizedBox(height: 24),
              Text(
                _error == null
                    ? 'No history at ${widget.app.databasePath} yet. In a terminal, run "harrier run", then check again.'
                    : 'Could not open ${widget.app.databasePath}: $_error',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => setState(_open), child: const Text('Check again')),
            ],
          ),
        ),
      ),
    );
  }
}
