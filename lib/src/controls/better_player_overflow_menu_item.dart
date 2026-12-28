// Flutter imports:
import 'package:flutter/material.dart';

///Menu item data used in overflow menu (3 dots).
class BetterPlayerOverflowMenuItem {
  BetterPlayerOverflowMenuItem(this.icon, this.title, this.onClicked, {this.isVisible});

  ///Icon of menu item
  final IconData icon;

  ///Title of menu item
  final String title;

  ///Callback when item is clicked
  final Function() onClicked;

  ///Asked each time the controls are built: whether to offer the item now.
  ///Always offered without it. Only for the app's quick actions.
  final bool Function()? isVisible;
}
