# ML Kit On-Device Translation: R8 (full mode) вырезает классы-регистраторы,
# которые ComponentDiscovery находит рефлексией. Без этих правил локальный
# перевод падает в release-сборке с MissingPluginException.
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
