void main() {
  var word = "සිංහල!";
  var cleaned = word.replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true), '').toLowerCase();
  print('Original: $word, Cleaned: $cleaned');
}
