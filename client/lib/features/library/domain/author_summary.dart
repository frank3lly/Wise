/// A lightweight author reference for the library screens.
class AuthorSummary {
  const AuthorSummary({required this.id, required this.name});

  final String id;
  final String name;

  @override
  bool operator ==(Object other) {
    return other is AuthorSummary && other.id == id && other.name == name;
  }

  @override
  int get hashCode => Object.hash(id, name);
}
