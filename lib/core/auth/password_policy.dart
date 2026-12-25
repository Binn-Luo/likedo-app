/// Shared client-side password requirements for sign-up and password reset.
/// Keep this aligned with the hosted Supabase Auth password security setting.
class PasswordPolicy {
  PasswordPolicy._();

  static const int minimumLength = 8;

  static bool isValid(String? value) =>
      (value ?? '').length >= minimumLength;
}
