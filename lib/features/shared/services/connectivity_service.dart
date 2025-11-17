import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Service for monitoring network connectivity
class ConnectivityService {
  final Connectivity _connectivity = Connectivity();

  /// Stream of connectivity status
  Stream<List<ConnectivityResult>> get connectivityStream => 
      _connectivity.onConnectivityChanged;

  /// Check current connectivity status
  Future<bool> hasConnection() async {
    final result = await _connectivity.checkConnectivity();
    return result.any((status) => 
        status == ConnectivityResult.mobile || 
        status == ConnectivityResult.wifi ||
        status == ConnectivityResult.ethernet);
  }

  /// Check if result indicates connection
  bool isConnected(List<ConnectivityResult> result) {
    return result.any((status) => 
        status == ConnectivityResult.mobile || 
        status == ConnectivityResult.wifi ||
        status == ConnectivityResult.ethernet);
  }
}

/// Provider for ConnectivityService
final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  return ConnectivityService();
});

/// Provider for connectivity status stream
final connectivityStatusProvider = StreamProvider<bool>((ref) {
  final service = ref.watch(connectivityServiceProvider);
  return service.connectivityStream.map((result) => service.isConnected(result));
});
