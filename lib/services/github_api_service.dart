import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:jaspr/jaspr.dart';

/// Official GitHub REST API v3 endpoint for public user repositories.
const String kGithubApiReposUrl =
    'https://api.github.com/users/desodre/repos?per_page=100&sort=updated';

class GitHubRepoMeta {
  final String name;
  final String fullName;
  final String htmlUrl;
  final int stargazersCount;
  final int forksCount;
  final String? language;
  final DateTime? pushedAt;
  final bool isArchived;

  const GitHubRepoMeta({
    required this.name,
    required this.fullName,
    required this.htmlUrl,
    required this.stargazersCount,
    required this.forksCount,
    this.language,
    this.pushedAt,
    this.isArchived = false,
  });

  factory GitHubRepoMeta.fromJson(Map<String, dynamic> json) {
    final rawPushed = json['pushed_at'] as String?;
    return GitHubRepoMeta(
      name: (json['name'] as String?) ?? '',
      fullName: (json['full_name'] as String?) ?? '',
      htmlUrl: (json['html_url'] as String?) ?? '',
      stargazersCount: (json['stargazers_count'] as num?)?.toInt() ?? 0,
      forksCount: (json['forks_count'] as num?)?.toInt() ?? 0,
      language: json['language'] as String?,
      pushedAt: rawPushed != null ? DateTime.tryParse(rawPushed)?.toLocal() : null,
      isArchived: (json['archived'] as bool?) ?? false,
    );
  }
}

/// Client-only, single-request GitHub REST API integration with clean fallback.
class GitHubApiService {
  static Map<String, GitHubRepoMeta>? _cache;
  static Future<Map<String, GitHubRepoMeta>>? _inflight;

  /// Returns a map keyed by lowercase repository name.
  ///
  /// Runs only in the browser (`kIsWeb`), executes a single deduplicated HTTP
  /// request per session to respect the 60 req/h public rate limit, and returns
  /// an empty map on rate-limit, offline, or non-200 responses so static data
  /// remains unaffected.
  static Future<Map<String, GitHubRepoMeta>> fetchRepos() {
    if (!kIsWeb) return Future.value(const {});
    if (_cache != null) return Future.value(_cache!);
    return _inflight ??= _loadRepos();
  }

  static Future<Map<String, GitHubRepoMeta>> _loadRepos() async {
    try {
      final response = await http
          .get(
            Uri.parse(kGithubApiReposUrl),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return const {};
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const {};

      final map = <String, GitHubRepoMeta>{};
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final repo = GitHubRepoMeta.fromJson(item);
          if (repo.name.isNotEmpty) {
            map[repo.name.toLowerCase()] = repo;
          }
        }
      }

      _cache = Map.unmodifiable(map);
      return _cache!;
    } catch (_) {
      return const {};
    } finally {
      _inflight = null;
    }
  }

  /// Extracts a lowercase repository slug from a `github.com/desodre/<repo>` URL.
  static String? extractRepoSlug(String? url) {
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host != 'github.com' && host != 'www.github.com') return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) return null;
    if (segments[0].toLowerCase() != 'desodre') return null;
    var repo = segments[1].toLowerCase();
    if (repo.endsWith('.git')) {
      repo = repo.substring(0, repo.length - 4);
    }
    return repo.isEmpty ? null : repo;
  }

  /// Formats `pushedAt` compactly using the portfolio's localized month abbreviations.
  static String formatPushedDate(DateTime date, List<String> monthAbbrs) {
    final monthIndex = date.month - 1;
    final month = (monthIndex >= 0 && monthIndex < monthAbbrs.length)
        ? monthAbbrs[monthIndex]
        : date.month.toString().padLeft(2, '0');
    return '$month ${date.year}';
  }
}
