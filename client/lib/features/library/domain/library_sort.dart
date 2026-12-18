/// The orders the library shelf can use.
enum LibrarySort {
  recent('Recent'),
  title('Title'),
  author('Author');

  const LibrarySort(this.label);

  final String label;
}
