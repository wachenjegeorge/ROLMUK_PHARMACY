import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_client.dart';

class AuthService extends ChangeNotifier {
  bool _isLoggedIn = false;
  String? _token;
  String? _username;
  String? _role;

  bool get isLoggedIn => _isLoggedIn;
  String? get username => _username;
  String? get role => _role;

  Future<bool> login(String username, String password) async {
    try {
      final response = await ApiClient.post('/auth/login', {
        'username': username,
        'password': password,
      });
      final token = response['access_token'];
      if (token != null) {
        await _saveToken(token, username);
        await _loadUserRole();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Login error: $e');
      return false;
    }
  }

  Future<void> _saveToken(String token, String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', token);
    await prefs.setString('username', username);
    _token = token;
    _username = username;
    _isLoggedIn = true;
    notifyListeners();
  }

  Future<void> _loadUserRole() async {
    try {
      final userData = await ApiClient.get('/users/me');
      final role = userData['role'];
      if (role != null) {
        _role = role as String;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Failed to load user role: $e');
    }
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('username');
    _token = null;
    _username = null;
    _role = null;
    _isLoggedIn = false;
    notifyListeners();
  }

  Future<void> loadFromStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    final username = prefs.getString('username');
    if (token != null) {
      _token = token;
      _username = username;
      _isLoggedIn = true;
      // Await so the role is known before the dashboard builds.
      await _loadUserRole();
      notifyListeners();
    }
  }
}