/// When to reload Leitner due-counts so the hub review card stays current.
Duration? delayUntilDueCountRefresh({
  required DateTime now,
  DateTime? firstNextReviewAt,
}) {
  if (firstNextReviewAt == null) return null;
  final delay = firstNextReviewAt.difference(now);
  if (delay <= Duration.zero) return Duration.zero;
  return delay + const Duration(seconds: 1);
}
