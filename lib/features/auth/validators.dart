/// Input validation utilities for auth forms.

class AuthValidators {
  /// Validates shop ID format (alphanumeric with hyphens, 3-50 chars).
  static String? validateShopId(String? value, {required bool isRequired}) {
    if (value == null || value.trim().isEmpty) {
      return isRequired ? 'Shop ID is required' : null;
    }

    final trimmed = value.trim();
    if (trimmed.length < 3) {
      return 'Shop ID must be at least 3 characters';
    }
    if (trimmed.length > 50) {
      return 'Shop ID must not exceed 50 characters';
    }
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(trimmed)) {
      return 'Shop ID can only contain letters, numbers, hyphens, and underscores';
    }
    return null;
  }

  /// Validates email or phone format.
  static String? validateEmailOrPhone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email or phone is required';
    }

    final trimmed = value.trim();

    // Check if it's an email
    if (trimmed.contains('@')) {
      if (!RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$')
          .hasMatch(trimmed)) {
        return 'Enter a valid email address';
      }
    } else {
      // Validate as phone (digits, +, -, spaces, parens)
      if (!RegExp(r'^[+]?[0-9\s\-()]{7,}$').hasMatch(trimmed)) {
        return 'Enter a valid phone number (at least 7 digits)';
      }
    }
    return null;
  }

  /// Validates password strength.
  static String? validatePassword(String? value, {required bool isSignup}) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }

    if (isSignup) {
      // Removed additional password checks for signup
      if (value.length < 8) {
        return 'Password must be at least 8 characters';
      }
    } else {
      if (value.length < 6) {
        return 'Password must be at least 6 characters';
      }
    }
    return null;
  }

  /// Gets password strength feedback for signup.
  static List<String> getPasswordStrengthFeedback(String password) {
    final feedback = <String>[];

    // Removed additional password strength feedback for signup
    if (password.length < 8) {
      feedback.add('• At least 8 characters');
    }

    return feedback;
  }
}
