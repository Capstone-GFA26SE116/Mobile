import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Centralized Application Configuration
/// Loads values from the '.env' file with safe defaults.
class AppConfig {
  static String? _read(String key) =>
      dotenv.isInitialized ? dotenv.maybeGet(key) : null;

  static const String defaultApiUrl = 'http://10.0.2.2:5036';
  static const String defaultLocalApiUrl = 'http://10.0.2.2:5036';

  static const String defaultAiUrl = 'http://10.0.2.2:8000';
  static const String defaultLocalAiUrl = 'http://10.0.2.2:8000';

  /// Whether the app should target the local backend server (Android emulator: 10.0.2.2)
  static bool get useLocalServer {
    final val = _read('USE_LOCAL_SERVER');
    return val?.toLowerCase() == 'true';
  }

  /// Base URL for the Core ASP.NET Core Backend
  static String get apiBaseUrl {
    if (useLocalServer) {
      return _read('API_LOCAL_URL') ?? defaultLocalApiUrl;
    }
    return _read('API_BASE_URL') ?? defaultApiUrl;
  }

  /// Whether the app should target the local AI Python service
  static bool get useLocalAi {
    final val = _read('USE_LOCAL_AI');
    return val?.toLowerCase() == 'true';
  }

  /// Base URL for the AI Cognitive Service (FastAPI)
  static String get aiServiceUrl {
    if (useLocalAi) {
      return _read('AI_LOCAL_URL') ?? defaultLocalAiUrl;
    }
    return _read('AI_SERVICE_URL') ?? defaultAiUrl;
  }

  static const String defaultGoogleServerClientId =
      '1025047063269-c7u6uu9lvcjdsho711bkoksjr741cfuf.apps.googleusercontent.com';

  /// Google Web Client ID for OAuth server authorization
  static String get googleServerClientId =>
      _read('GOOGLE_SERVER_CLIENT_ID') ?? defaultGoogleServerClientId;
}
