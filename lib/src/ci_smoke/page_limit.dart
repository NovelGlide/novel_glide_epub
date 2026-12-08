/// Boundary fixture for the PR mutation check.
class PageLimit {
  const PageLimit();

  bool includes(int page, int lastPage) => page <= lastPage;
}
