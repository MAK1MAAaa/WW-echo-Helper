import 'dart:async';
import 'dart:js_interop';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:web/web.dart' as web;

@JS('ort.env.wasm')
external _WasmOptions get _wasm;

extension type _WasmOptions(JSObject _) implements JSObject {
  external set numThreads(int value);
  external set proxy(bool value);
  external set wasmPaths(String value);
}

// 识别器合并并发请求。模型加载失败后重试时，无需再次执行已加载的脚本。
bool _runtimeReady = false;

Future<OrtSession> createEchoOcrSession(String asset) async {
  if (!_runtimeReady) {
    final directory = Uri.parse(web.document.baseURI)
        .resolve('vendor/onnxruntime/');
    final ready = Completer<void>();
    final script = web.HTMLScriptElement()
      ..src = directory.resolve('ort.wasm.min.js').toString()
      ..onload = ((web.Event _) => ready.complete()).toJS
      ..onerror = ((web.Event _) => ready.completeError(
        const FormatException('截图识别组件加载失败，请重试。'),
      )).toJS;
    web.document.head!.append(script);
    try {
      await ready.future;
      // 代理 Worker 在未开启跨域隔离的页面也能将推理移出 UI 线程。
      _wasm
        ..numThreads = 1
        ..proxy = true
        ..wasmPaths = directory.toString();
      _runtimeReady = true;
    } catch (_) {
      script.remove();
      rethrow;
    }
  }
  return OnnxRuntime().createSession('assets/$asset');
}
