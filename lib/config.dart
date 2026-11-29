/// Fixed IDs for the Life Dashboard (dashboard account: mayerloh@gmail.com).
class AppConfig {
  /// "Receipt Expenses" Google Sheet (in Life Dashboard / Receipts): the
  /// Expenses and Categories tabs. Separate from the Life Dashboard ledger
  /// since 29 Nov 2026.
  static const expensesSpreadsheetId =
      '1DklC_w0s2zSKgq69IbXS8fc3sib10HCxFGxUrjepn3Q';

  /// Drive folder: Life Dashboard / Receipts.
  static const receiptsFolderId = '10Vw7l3lEzJeg9mo2Op-LkO5tKxEKxpDk';

  /// "Web application" OAuth client ID from the Google Cloud project.
  /// Android sign-in needs it as the server client ID. Filled in after setup.
  static const webClientId =
      '4896366558-r7su3se43fi58jrjob0jokth4ete9j09.apps.googleusercontent.com';

  /// Build number, set by the automatic build ("dev" for local builds).
  static const buildNumber = String.fromEnvironment('BUILD_NUMBER', defaultValue: 'dev');

  /// Default Gemini model; can be changed in Settings.
  /// Main model: fast and, in practice, rarely busy (chosen 26 Nov 2026).
  static const defaultGeminiModel = 'gemini-3.5-flash-lite';

  /// Tried in order, once each, when the main model is busy. Each model has
  /// its own free daily allowance. Editable (or clearable) in Settings.
  static const backupGeminiModels = 'gemini-3.5-flash, gemini-3.8-flash';
}
