import 'package:flutter/material.dart';

const _plainDuration = Duration(seconds: 4);
const _withActionDuration = Duration(seconds: 5);

/// Shows [message] in a SnackBar, replacing the one on screen (so a fast
/// series of actions never queues up a line of old messages).
///
/// With [actionLabel] + [onAction] the SnackBar gets a button (UNDO, CART).
/// Returns the controller, so a caller can react when the SnackBar closes
/// (e.g. finish a delete once UNDO is no longer possible).
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnack(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  assert(
    (actionLabel == null) == (onAction == null),
    'actionLabel and onAction go together',
  );
  final hasAction = actionLabel != null;
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      action: hasAction
          ? SnackBarAction(label: actionLabel, onPressed: onAction!)
          : null,
      // Since Flutter 3.29 a SnackBar WITH an action stays on screen until
      // something else hides it (persist defaults to true). "Added to cart"
      // must not hang there forever: give the user a bit more time to hit
      // UNDO than to read a plain message, then close it.
      persist: false,
      duration: hasAction ? _withActionDuration : _plainDuration,
    ),
  );
}
