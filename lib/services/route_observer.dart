import 'package:material_ui/material_ui.dart';

/// Lets a screen find out when another route is pushed over it or popped off
/// it. The puzzle screen uses this to pause its clock.
final RouteObserver<ModalRoute<void>> routeObserver =
    RouteObserver<ModalRoute<void>>();
