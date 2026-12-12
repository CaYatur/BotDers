import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// sherpa_onnx paketinin yanında gelen onnxruntime kütüphanesine doğrudan erişim.
///
/// Bazı Türkçe sesler (EMA Lightning, Okur, Ahenk Cep) sherpa'nın tanıdığı bir model türü
/// değil; birkaç küçük ONNX grafiği ve aradaki hesaplarla çalışıyorlar. Onları çalıştırmak için
/// aynı onnxruntime'ın C arayüzünü kullanıyoruz; uygulamaya ikinci bir kopya eklenmiyor.
/// Yalnızca bu seslerin ihtiyaç duyduğu küçük bir parça bağlandı: oturum açma, float ve int64
/// tensörlerle çalıştırma.
class Ort {
  Ort._(this._api, this.version);

  final Pointer<Pointer<Void>> _api;

  /// onnxruntime sürümü, ör. "1.23.2".
  final String version;

  static Ort? _instance;

  /// Bu sürümün beklediği C arayüzü sürümü (onnxruntime 1.23).
  static const apiVersion = 23;

  /// onnxruntime'ı açar. Kütüphane bulunamazsa ya da arayüz uyuşmazsa hata verir.
  static Ort get instance => _instance ??= _open();

  static Ort _open() {
    final lib = _library();
    final getBase =
        lib.lookupFunction<Pointer<Pointer<Void>> Function(), Pointer<Pointer<Void>> Function()>('OrtGetApiBase');
    final base = getBase();
    if (base == nullptr) throw StateError('onnxruntime arayüzü alınamadı');
    final getApi = base[0].cast<NativeFunction<Pointer<Void> Function(Uint32)>>().asFunction<Pointer<Void> Function(int)>();
    final getVersion = base[1].cast<NativeFunction<Pointer<Utf8> Function()>>().asFunction<Pointer<Utf8> Function()>();
    final version = getVersion().toDartString();
    final api = getApi(apiVersion);
    if (api == nullptr) {
      throw StateError('onnxruntime $version, $apiVersion sürümlü arayüzü sağlamıyor');
    }
    return Ort._(api.cast<Pointer<Void>>(), version);
  }

  static DynamicLibrary _library() {
    final names = <String>[
      if (Platform.isAndroid || Platform.isLinux) 'libonnxruntime.so',
      if (Platform.isWindows) 'onnxruntime.dll',
      if (Platform.isMacOS) ...['libonnxruntime.1.23.2.dylib', 'libonnxruntime.dylib'],
      if (Platform.isIOS) 'sherpa_onnx.framework/sherpa_onnx',
    ];
    Object? last;
    for (final n in names) {
      try {
        final lib = DynamicLibrary.open(n);
        if (lib.providesSymbol('OrtGetApiBase')) return lib;
      } catch (e) {
        last = e;
      }
    }
    final self = DynamicLibrary.process();
    if (self.providesSymbol('OrtGetApiBase')) return self;
    throw StateError('onnxruntime kütüphanesi bulunamadı: $last');
  }

  // ---- C arayüzündeki işlevlerin sıra numaraları (onnxruntime_c_api.h, OrtApi) ----
  static const _getErrorMessage = 2;
  static const _createEnv = 3;
  static const _createSession = 7;
  static const _run = 9;
  static const _createSessionOptions = 10;
  static const _setGraphOptimizationLevel = 23;
  static const _setIntraOpNumThreads = 24;
  static const _sessionGetInputCount = 30;
  static const _sessionGetOutputCount = 31;
  static const _sessionGetInputName = 36;
  static const _sessionGetOutputName = 37;
  static const _createTensorWithData = 49;
  static const _getTensorMutableData = 51;
  static const _getTensorElementType = 60;
  static const _getDimensionsCount = 61;
  static const _getDimensions = 62;
  static const _getTensorTypeAndShape = 65;
  static const _createCpuMemoryInfo = 69;
  static const _allocatorFree = 76;
  static const _getAllocatorWithDefaultOptions = 78;
  static const _releaseStatus = 93;
  static const _releaseSession = 95;
  static const _releaseValue = 96;
  static const _releaseTensorTypeAndShapeInfo = 99;
  static const _releaseSessionOptions = 100;

  static const typeFloat = 1;
  static const typeInt64 = 7;

  Pointer<NativeFunction<T>> _fn<T extends Function>(int index) => _api[index].cast<NativeFunction<T>>();

  late final _errorMessage = _fn<Pointer<Utf8> Function(Pointer<Void>)>(_getErrorMessage)
      .asFunction<Pointer<Utf8> Function(Pointer<Void>)>();
  late final _releaseStatusFn =
      _fn<Void Function(Pointer<Void>)>(_releaseStatus).asFunction<void Function(Pointer<Void>)>();

  void _release(int index, Pointer<Void> p) {
    if (p == nullptr) return;
    _fn<Void Function(Pointer<Void>)>(index).asFunction<void Function(Pointer<Void>)>()(p);
  }

  /// Bir C çağrısının döndürdüğü durumu denetler; hata varsa iletisiyle birlikte fırlatır.
  void _check(Pointer<Void> status, String what) {
    if (status == nullptr) return;
    final msg = _errorMessage(status).toDartString();
    _releaseStatusFn(status);
    throw OrtException('$what: $msg');
  }

  late final Pointer<Void> _env = () {
    final out = calloc<Pointer<Void>>();
    try {
      final f = _fn<Pointer<Void> Function(Int32, Pointer<Utf8>, Pointer<Pointer<Void>>)>(_createEnv)
          .asFunction<Pointer<Void> Function(int, Pointer<Utf8>, Pointer<Pointer<Void>>)>();
      final id = 'botders'.toNativeUtf8();
      try {
        _check(f(3, id, out), 'ortam açılamadı');
      } finally {
        calloc.free(id);
      }
      return out.value;
    } finally {
      calloc.free(out);
    }
  }();

  late final Pointer<Void> _cpu = () {
    final out = calloc<Pointer<Void>>();
    try {
      final f = _fn<Pointer<Void> Function(Int32, Int32, Pointer<Pointer<Void>>)>(_createCpuMemoryInfo)
          .asFunction<Pointer<Void> Function(int, int, Pointer<Pointer<Void>>)>();
      _check(f(0, 0, out), 'bellek bilgisi alınamadı');
      return out.value;
    } finally {
      calloc.free(out);
    }
  }();

  late final Pointer<Void> _allocator = () {
    final out = calloc<Pointer<Void>>();
    try {
      final f = _fn<Pointer<Void> Function(Pointer<Pointer<Void>>)>(_getAllocatorWithDefaultOptions)
          .asFunction<Pointer<Void> Function(Pointer<Pointer<Void>>)>();
      _check(f(out), 'ayırıcı alınamadı');
      return out.value;
    } finally {
      calloc.free(out);
    }
  }();

  /// Bir ONNX dosyasını açar.
  OrtSession open(String path, {int threads = 2}) {
    final opts = calloc<Pointer<Void>>();
    final out = calloc<Pointer<Void>>();
    Pointer<Void> options = nullptr;
    try {
      _check(
          _fn<Pointer<Void> Function(Pointer<Pointer<Void>>)>(_createSessionOptions)
              .asFunction<Pointer<Void> Function(Pointer<Pointer<Void>>)>()(opts),
          'oturum ayarları');
      options = opts.value;
      _check(
          _fn<Pointer<Void> Function(Pointer<Void>, Int32)>(_setIntraOpNumThreads)
              .asFunction<Pointer<Void> Function(Pointer<Void>, int)>()(options, threads),
          'iş parçacığı sayısı');
      _check(
          _fn<Pointer<Void> Function(Pointer<Void>, Int32)>(_setGraphOptimizationLevel)
              .asFunction<Pointer<Void> Function(Pointer<Void>, int)>()(options, 99),
          'eniyileme düzeyi');
      // Windows'ta dosya yolu geniş karakterle (UTF-16) verilir.
      final Pointer<Void> nativePath =
          Platform.isWindows ? path.toNativeUtf16().cast() : path.toNativeUtf8().cast();
      try {
        final create = _fn<Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Pointer<Void>>)>(
                _createSession)
            .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Pointer<Void>>)>();
        _check(create(_env, nativePath, options, out), 'model açılamadı ($path)');
      } finally {
        calloc.free(nativePath);
      }
      final session = out.value;
      return OrtSession._(this, session, _names(session, true), _names(session, false));
    } finally {
      _release(_releaseSessionOptions, options);
      calloc.free(opts);
      calloc.free(out);
    }
  }

  List<String> _names(Pointer<Void> session, bool inputs) {
    final count = calloc<Size>();
    final name = calloc<Pointer<Utf8>>();
    try {
      _check(
          _fn<Pointer<Void> Function(Pointer<Void>, Pointer<Size>)>(
                  inputs ? _sessionGetInputCount : _sessionGetOutputCount)
              .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Size>)>()(session, count),
          'giriş/çıkış sayısı');
      final get = _fn<Pointer<Void> Function(Pointer<Void>, Size, Pointer<Void>, Pointer<Pointer<Utf8>>)>(
              inputs ? _sessionGetInputName : _sessionGetOutputName)
          .asFunction<Pointer<Void> Function(Pointer<Void>, int, Pointer<Void>, Pointer<Pointer<Utf8>>)>();
      final free = _fn<Pointer<Void> Function(Pointer<Void>, Pointer<Void>)>(_allocatorFree)
          .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Void>)>();
      final out = <String>[];
      for (var i = 0; i < count.value; i++) {
        _check(get(session, i, _allocator, name), 'giriş/çıkış adı');
        out.add(name.value.toDartString());
        _check(free(_allocator, name.value.cast()), 'ad belleği');
      }
      return out;
    } finally {
      calloc.free(count);
      calloc.free(name);
    }
  }

  Pointer<Void> _tensor(OrtTensor t, Arena arena) {
    final shape = arena<Int64>(t.shape.length);
    for (var i = 0; i < t.shape.length; i++) {
      shape[i] = t.shape[i];
    }
    final Pointer<Void> data;
    final int bytes;
    final int type;
    final values = t.data;
    if (values is Float32List) {
      final p = arena<Float>(values.isEmpty ? 1 : values.length);
      p.asTypedList(values.length).setAll(0, values);
      data = p.cast();
      bytes = values.length * 4;
      type = typeFloat;
    } else if (values is Int64List) {
      final p = arena<Int64>(values.isEmpty ? 1 : values.length);
      p.asTypedList(values.length).setAll(0, values);
      data = p.cast();
      bytes = values.length * 8;
      type = typeInt64;
    } else {
      throw ArgumentError('Yalnızca Float32List ve Int64List destekleniyor');
    }
    final out = arena<Pointer<Void>>();
    final f = _fn<Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Size, Pointer<Int64>, Size, Int32,
            Pointer<Pointer<Void>>)>(_createTensorWithData)
        .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Void>, int, Pointer<Int64>, int, int,
            Pointer<Pointer<Void>>)>();
    _check(f(_cpu, data, bytes, shape, t.shape.length, type, out), 'tensör oluşturulamadı');
    return out.value;
  }

  OrtTensor _read(Pointer<Void> value) {
    final info = calloc<Pointer<Void>>();
    final count = calloc<Size>();
    final type = calloc<Int32>();
    final data = calloc<Pointer<Void>>();
    try {
      _check(
          _fn<Pointer<Void> Function(Pointer<Void>, Pointer<Pointer<Void>>)>(_getTensorTypeAndShape)
              .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Pointer<Void>>)>()(value, info),
          'tensör biçimi');
      try {
        _check(
            _fn<Pointer<Void> Function(Pointer<Void>, Pointer<Int32>)>(_getTensorElementType)
                .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Int32>)>()(info.value, type),
            'tensör türü');
        _check(
            _fn<Pointer<Void> Function(Pointer<Void>, Pointer<Size>)>(_getDimensionsCount)
                .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Size>)>()(info.value, count),
            'boyut sayısı');
        final dims = calloc<Int64>(count.value == 0 ? 1 : count.value);
        try {
          _check(
              _fn<Pointer<Void> Function(Pointer<Void>, Pointer<Int64>, Size)>(_getDimensions)
                  .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Int64>, int)>()(
                  info.value, dims, count.value),
              'boyutlar');
          final shape = List<int>.generate(count.value, (i) => dims[i]);
          final n = shape.fold<int>(1, (a, b) => a * b);
          _check(
              _fn<Pointer<Void> Function(Pointer<Void>, Pointer<Pointer<Void>>)>(_getTensorMutableData)
                  .asFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Pointer<Void>>)>()(value, data),
              'tensör verisi');
          if (type.value == typeFloat) {
            return OrtTensor(Float32List.fromList(data.value.cast<Float>().asTypedList(n)), shape);
          }
          if (type.value == typeInt64) {
            return OrtTensor(Int64List.fromList(data.value.cast<Int64>().asTypedList(n)), shape);
          }
          throw OrtException('Desteklenmeyen çıkış türü: ${type.value}');
        } finally {
          calloc.free(dims);
        }
      } finally {
        _release(_releaseTensorTypeAndShapeInfo, info.value);
      }
    } finally {
      calloc.free(info);
      calloc.free(count);
      calloc.free(type);
      calloc.free(data);
    }
  }
}

class OrtException implements Exception {
  final String message;
  OrtException(this.message);
  @override
  String toString() => 'OrtException: $message';
}

/// Bir tensör: düz veri (Float32List ya da Int64List) ve biçimi.
class OrtTensor {
  final TypedData data;
  final List<int> shape;
  OrtTensor(this.data, this.shape) {
    final n = shape.fold<int>(1, (a, b) => a * b);
    final len = data is Float32List ? (data as Float32List).length : (data as Int64List).length;
    if (n != len) throw ArgumentError('Biçim $shape, $len değerle uyuşmuyor');
  }

  factory OrtTensor.float(List<double> values, List<int> shape) => OrtTensor(Float32List.fromList(values), shape);
  factory OrtTensor.int64(List<int> values, List<int> shape) => OrtTensor(Int64List.fromList(values), shape);

  Float32List get floats => data as Float32List;
  Int64List get ints => data as Int64List;
}

/// Açılmış bir ONNX modeli.
class OrtSession {
  OrtSession._(this._ort, this._session, this.inputs, this.outputs);

  final Ort _ort;
  Pointer<Void> _session;
  final List<String> inputs;
  final List<String> outputs;

  /// Modeli çalıştırır; tüm çıkışları adlarıyla döndürür.
  Map<String, OrtTensor> run(Map<String, OrtTensor> feeds) {
    if (_session == nullptr) throw StateError('Oturum kapatılmış');
    for (final name in inputs) {
      if (!feeds.containsKey(name)) throw ArgumentError('Eksik giriş: $name');
    }
    return using((arena) {
      final n = inputs.length;
      final inNames = arena<Pointer<Utf8>>(n);
      final inValues = arena<Pointer<Void>>(n);
      final outNames = arena<Pointer<Utf8>>(outputs.length);
      final outValues = arena<Pointer<Void>>(outputs.length);
      for (var i = 0; i < outputs.length; i++) {
        outValues[i] = nullptr;
      }
      final created = <Pointer<Void>>[];
      try {
        for (var i = 0; i < n; i++) {
          inNames[i] = inputs[i].toNativeUtf8(allocator: arena);
          final v = _ort._tensor(feeds[inputs[i]]!, arena);
          created.add(v);
          inValues[i] = v;
        }
        for (var i = 0; i < outputs.length; i++) {
          outNames[i] = outputs[i].toNativeUtf8(allocator: arena);
        }
        final run = _ort
            ._fn<
                Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Pointer<Utf8>>, Pointer<Pointer<Void>>,
                    Size, Pointer<Pointer<Utf8>>, Size, Pointer<Pointer<Void>>)>(Ort._run)
            .asFunction<
                Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Pointer<Utf8>>, Pointer<Pointer<Void>>,
                    int, Pointer<Pointer<Utf8>>, int, Pointer<Pointer<Void>>)>();
        _ort._check(run(_session, nullptr, inNames, inValues, n, outNames, outputs.length, outValues), 'çalıştırma');
        final result = <String, OrtTensor>{};
        for (var i = 0; i < outputs.length; i++) {
          result[outputs[i]] = _ort._read(outValues[i]);
        }
        return result;
      } finally {
        for (final v in created) {
          _ort._release(Ort._releaseValue, v);
        }
        for (var i = 0; i < outputs.length; i++) {
          _ort._release(Ort._releaseValue, outValues[i]);
        }
      }
    });
  }

  void close() {
    _ort._release(Ort._releaseSession, _session);
    _session = nullptr;
  }
}
