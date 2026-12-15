/// 校验与写入按提交顺序完成。调用方收到各自的错误，后续保存可以继续。
class LibraryWriteQueue {
  Future<void> _pending = Future.value();

  Future<void> enqueue(Future<void> Function() write) {
    // 前一个调用方先确认已保存的快照，再开始可能同步失败的下一次校验。
    final result = _pending.then((_) => Future<void>.microtask(write));
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> flush() async {
    // 等待期间仍可能有新的背包输入或主题切换排到队尾。
    while (true) {
      final tail = _pending;
      await tail;
      if (identical(tail, _pending)) return;
    }
  }
}
