/// Daftar tag shared element di satu tempat agar tidak ada tag kembar
/// antar fitur.
abstract final class HeroTags {
  /// Ikon kartu metrik token: beranda / tab Host ⇄ halaman Pemakaian Token.
  static String tokenUsageIcon(String origin) => 'token-usage-icon-$origin';

  /// Angka total token: kartu metrik ⇄ kartu ringkasan Pemakaian Token.
  static String tokenUsageValue(String origin) => 'token-usage-value-$origin';

  /// Kartu agen: beranda ⇄ Agent Hub.
  static const Object agentHub = 'agent-hub';

  /// Ikon file: daftar perubahan ⇄ halaman diff file.
  static String diffFileIcon(String path) => 'diff-file-icon-$path';
}
