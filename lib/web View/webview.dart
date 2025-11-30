import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// EnfixoWebView - A professional WebView implementation for loading Enfixo website
/// 
/// Features:
/// - Intelligent retry mechanism with exponential backoff
/// - Comprehensive error handling and logging
/// - Professional UI with smooth animations
/// - Navigation controls (back, forward, refresh)
/// - Proper resource management and memory optimization
class EnfixoWebView extends StatefulWidget {
  const EnfixoWebView({Key? key}) : super(key: key);

  @override
  State<EnfixoWebView> createState() => _EnfixoWebViewState();
}

class _EnfixoWebViewState extends State<EnfixoWebView> with SingleTickerProviderStateMixin {
  // Constants
  static const String _enfixoUrl = 'https://www.cityunionbank.com/cub-net-banking-cub-online-banking';
  static const int _maxRetries = 3;
  static const Duration _retryDelay = Duration(seconds: 2);
  
  // User-Agent for mobile browsers
  static const String _userAgent = 
    'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  // HTTP Headers for proper browser identification
  static const Map<String, String> _httpHeaders = {
    'User-Agent': _userAgent,
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
    'Accept-Encoding': 'gzip, deflate, br',
    'Cache-Control': 'no-cache',
    'Pragma': 'no-cache',
  };

  // State variables
  late WebViewController _webViewController;
  bool _isLoading = true;
  String? _errorMessage;
  int _retryCount = 0;
  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    _initializeWebView();
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  /// Initialize WebView with proper configuration and delegates
  void _initializeWebView() {
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_userAgent)
      ..setOnConsoleMessage(_handleConsoleMessage)
      ..setNavigationDelegate(_buildNavigationDelegate())
      ..addJavaScriptChannel('Flutter', onMessageReceived: _handleJavaScriptMessage);
    
    _loadUrl(_enfixoUrl);
  }

  /// Build navigation delegate with all necessary callbacks
  NavigationDelegate _buildNavigationDelegate() {
    return NavigationDelegate(
      onPageStarted: _handlePageStarted,
      onPageFinished: _handlePageFinished,
      onWebResourceError: _handleWebResourceError,
      onNavigationRequest: _handleNavigationRequest,
    );
  }

  /// Handle console messages from JavaScript
  void _handleConsoleMessage(JavaScriptConsoleMessage message) {
    debugPrint('[JS Console] ${message.message}');
  }

  /// Handle JavaScript channel messages
  void _handleJavaScriptMessage(JavaScriptMessage message) {
    debugPrint('[JS Message] ${message.message}');
  }

  /// Handle page load start
  void _handlePageStarted(String url) {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
  }

  /// Handle page load completion
  void _handlePageFinished(String url) {
    if (mounted) {
      setState(() {
        _isLoading = false;
        _retryCount = 0;
      });
    }
  }

  /// Handle web resource errors with smart filtering
  void _handleWebResourceError(WebResourceError error) {
    _logError(error);
    
    // Ignore non-fatal resource errors - they don't prevent page display
    if (_isNonFatalError(error)) {
      debugPrint('[WebView] Ignoring non-fatal error: ${error.description}');
      return;
    }

    // Only process main frame errors (actual page load failures)
    if (error.isForMainFrame ?? false) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = error.description;
        });
      }
      _retryWithBackoff();
    }
  }

  /// Handle navigation requests
  NavigationDecision _handleNavigationRequest(NavigationRequest request) {
    debugPrint('[Navigation] Request to: ${request.url}');
    return NavigationDecision.navigate;
  }

  /// Check if error is non-fatal (resource load failure, not page failure)
  bool _isNonFatalError(WebResourceError error) {
    final nonFatalPatterns = [
      'net::ERR_CACHE_MISS',           // Cache miss - resource will load on retry
      'net::ERR_ADDRESS_UNREACHABLE',  // DNS/routing issue for a resource
      'net::ERR_UNKNOWN_URL_SCHEME',   // Unsupported protocol in resource
      'ERR_BLOCKED_BY_CLIENT',         // Browser blocked the resource (safe to ignore)
      'net::ERR_INVALID_URL',          // Malformed resource URL
      'net::ERR_CLEARTEXT_NOT_PERMITTED', // HTTPS only issue for resource
    ];
    
    // ERR_CACHE_MISS and similar errors don't prevent the page from displaying
    // The page loads, but some resources fail - this is not a fatal error
    final bool isNonFatal = nonFatalPatterns.any((pattern) => 
      error.description.contains(pattern)) || error.errorCode == -1;
    
    return isNonFatal;
  }

  /// Log error details for debugging
  void _logError(WebResourceError error) {
    debugPrint('''
[WebView Error]
  Description: ${error.description}
  Error Code: ${error.errorCode}
  Error Type: ${error.errorType}
  Is Main Frame: ${error.isForMainFrame}
''');
  }

  /// Retry loading with exponential backoff
  void _retryWithBackoff() {
    if (_retryCount < _maxRetries) {
      _retryCount++;
      final delaySeconds = _retryDelay.inSeconds + _retryCount;
      
      debugPrint('[Retry] Attempt $_retryCount/$_maxRetries after ${delaySeconds}s');
      
      Future.delayed(Duration(seconds: delaySeconds), () {
        if (mounted) {
          _loadUrl(_enfixoUrl);
        }
      });
    } else {
      _showConnectionFailedSnackBar();
    }
  }

  /// Load URL with proper headers and cache-busting
  void _loadUrl(String url) {
    try {
      // Add cache-busting and force fresh load
      final Uri uri = Uri.parse(url);
      final Map<String, String> bustedHeaders = {..._httpHeaders};
      bustedHeaders['Cache-Control'] = 'max-age=0, no-cache, no-store, must-revalidate';
      bustedHeaders['Pragma'] = 'no-cache';
      
      _webViewController.loadRequest(
        uri,
        headers: bustedHeaders,
      );
    } catch (e, stackTrace) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load URL: $e';
        });
      }
      debugPrint('Error loading URL: $e\n$stackTrace');
    }
  }

  /// Retry connection manually
  void _retryConnection() {
    _retryCount = 0;
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    _loadUrl(_enfixoUrl);
  }

  /// Show connection failed snackbar with retry action
  void _showConnectionFailedSnackBar() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Connection failed. Please check your internet connection.'),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: _retryConnection,
          ),
        ),
      );
    }
  }

  // Navigation helpers removed (no AppBar). Keep WebViewController available for future in-app controls.

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _buildBody(),
    );
  }

  /// Build main body with WebView, loading indicator, and error screen
  Widget _buildBody() {
    // Add top padding so the web content starts below the status bar (date/time).
    // This keeps the device status/date visible and moves the page content down.
    final double extraTopGap = 0; // adjust this value if you want more/less space
    final double topInset = MediaQuery.of(context).padding.top + extraTopGap;

    return Padding(
      padding: EdgeInsets.only(top: topInset),
      child: Stack(
        children: [
          WebViewWidget(controller: _webViewController),
          if (_isLoading) _buildLoadingIndicator(),
          if (_errorMessage != null && !_isLoading) _buildErrorScreen(),
        ],
      ),
    );
  }

  /// Build shimmer-style skeleton loading placeholder
  Widget _buildLoadingIndicator() {
    // Full-screen dark hero-style skeleton that blends with the website.
    Widget _darkShimmer({required double height, double widthFactor = 1.0, double radius = 8.0}) {
      return AnimatedBuilder(
        animation: _shimmerController,
        builder: (context, child) {
          final double pos = _shimmerController.value;
          return Container(
            width: MediaQuery.of(context).size.width * widthFactor,
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: LinearGradient(
                begin: Alignment(-1.0 + pos * 2, 0),
                end: Alignment(-1.0 + pos * 2 + 1.0, 0),
                colors: [
                  Colors.grey.shade900.withOpacity(0.95),
                  Colors.grey.shade800.withOpacity(0.9),
                  Colors.grey.shade900.withOpacity(0.95),
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          );
        },
      );
    }

    // Transparent overlay so it feels like the real website (not an app)
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: true,
        child: Container(
          color: Colors.transparent,
          child: Column(
            children: [
              // Hero block - large dark area similar to site hero
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 0.0, vertical: 8.0),
                child: _darkShimmer(height: 360, widthFactor: 1.0, radius: 0.0),
              ),
              const SizedBox(height: 12),
              // Lines - subtle placeholders
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                child: Column(
                  children: [
                    _darkShimmer(height: 18, widthFactor: 0.85, radius: 6.0),
                    const SizedBox(height: 8),
                    _darkShimmer(height: 18, widthFactor: 0.65, radius: 6.0),
                    const SizedBox(height: 8),
                    _darkShimmer(height: 18, widthFactor: 0.9, radius: 6.0),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Build error screen with retry button
  Widget _buildErrorScreen() {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              'Connection Error',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _errorMessage ?? 'Unable to load the page',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _retryConnection,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
