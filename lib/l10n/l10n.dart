import 'package:flutter/widgets.dart';

import 'generated/app_localizations.dart';

/// Looks up the localisations, falling back to English.
///
/// Widget tests pump pages into a bare `MaterialApp` without the localisation
/// delegates, and a missing catalogue should not crash a screen; production
/// always registers the delegates in `SayuriApp`.
AppLocalizations l10nFor(BuildContext context) =>
    Localizations.of<AppLocalizations>(context, AppLocalizations) ??
    lookupAppLocalizations(const Locale('en'));
