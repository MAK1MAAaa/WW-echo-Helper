# PP-OCRv5 mobile recognition model

The upstream model and character dictionary come from PaddlePaddle PaddleOCR.
The bundled Chinese mobile recognition model is derived from the ONNX
conversion distributed by RapidAI with RapidOCR 3.10.0. Its weights are
unchanged. A final ArgMax, Cast to int32, and ReduceMax expose the per-timestep
class index and score. The dictionary keeps the order in the original
`character` metadata.

Licensed under the Apache License, Version 2.0. See the accompanying LICENSE.

- [PaddleOCR model card](https://huggingface.co/PaddlePaddle/PP-OCRv5_mobile_rec)
- [RapidOCR model manifest](https://github.com/RapidAI/RapidOCR/blob/v3.10.0/python/rapidocr/default_models.yaml)
- [ONNX model artifact](https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/v3.10.0/onnx/PP-OCRv5/rec/ch_PP-OCRv5_rec_mobile.onnx)
- Upstream ONNX SHA-256 `5825fc7ebf84ae7a412be049820b4d86d77620f204a041697b0494669b1742c5`
- Bundled ONNX SHA-256 `2c31db12641a3f4576e71d4a66cf527c535f0109813a8b67b2ae6ab94550474e`
