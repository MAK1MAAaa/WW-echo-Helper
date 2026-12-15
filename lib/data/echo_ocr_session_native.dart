import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

Future<OrtSession> createEchoOcrSession(String asset) =>
    OnnxRuntime().createSessionFromAsset(
      asset,
      options: OrtSessionOptions(intraOpNumThreads: 2, interOpNumThreads: 1),
    );
