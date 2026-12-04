// Single-threaded WASM works without cross-origin isolation. Inference still
// runs outside the Flutter UI thread through ONNX Runtime's proxy worker.
ort.env.wasm.numThreads = 1;
ort.env.wasm.proxy = true;
ort.env.wasm.wasmPaths = new URL('vendor/onnxruntime/', document.baseURI).href;
