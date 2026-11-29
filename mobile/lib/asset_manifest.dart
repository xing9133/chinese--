import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// Small build-generated manifest. Empty development manifests disable fast path.
class PoetryAssetManifest {
  const PoetryAssetManifest(this.digests);
  final Map<String,String> digests;
  static PoetryAssetManifest parse(String raw){
    final obj=jsonDecode(raw);
    if(obj is! Map||obj['version']!=1||obj['digests'] is! Map)throw const FormatException('资源清单无效');
    final out=<String,String>{};
    for(final e in (obj['digests'] as Map).entries){
      if(e.key is! String||e.value is! String||!RegExp(r'^[a-f0-9]{64}$').hasMatch(e.value as String))throw const FormatException('资源摘要无效');
      out[e.key as String]=e.value as String;
    }
    return PoetryAssetManifest(out);
  }
  static Future<PoetryAssetManifest?> load()async{
    try{return parse(await rootBundle.loadString('assets/bundled_manifest.json'));}catch(_){return null;}
  }
  String? digest(String path)=>digests[path];
  String? combined(List<String> paths){
    if(paths.isEmpty||paths.any((p)=>!digests.containsKey(p)))return null;
    return sha256.convert(utf8.encode(jsonEncode([for(final p in paths)[p,digests[p]]]))).toString();
  }
}
