import 'dart:isolate';

/// Ends the current isolate together with its [owner] (a control port).
///
/// PATCH (see PATCH.md): when Android destroys the Flutter engine but keeps
/// the process, the main isolate ends – helper isolates it started do not.
/// They share its heap, so the whole memory of the app stayed.
void endWithOwner(SendPort owner) {
  final self = Isolate.current;
  final ownerGone = RawReceivePort((_) => self.kill());
  Isolate(owner).addOnExitListener(ownerGone.sendPort);
}
