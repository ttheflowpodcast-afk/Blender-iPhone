import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

// Foreground session works without host entitlements. Each transfer has one delegate and one task.
final class ModelTransfer: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
  let entry: CatalogModel
  let output: URL
  let progress: @Sendable (Int, Double) -> Void
  let finish: @Sendable (Bool, Data?) -> Void
  private var lastTime: TimeInterval = 0
  private var lastTotal = 0
  private var valid = false
  init(
    _ entry: CatalogModel, file: URL, progress: @escaping @Sendable (Int, Double) -> Void,
    finish: @escaping @Sendable (Bool, Data?) -> Void
  ) {
    self.entry = entry
    output = file
    self.progress = progress
    self.finish = finish
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
  ) {
    guard totalBytesWritten <= entry.byteCount else {
      downloadTask.cancel()
      return
    }
    let now = ProcessInfo.processInfo.systemUptime
    if now - lastTime > 0.25 {
      let rate =
        lastTime > 0 ? Double(max(0, Int(totalBytesWritten) - lastTotal)) / (now - lastTime) : 0
      lastTime = now
      lastTotal = Int(totalBytesWritten)
      progress(lastTotal, rate)
    }
  }
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    guard let http = downloadTask.response as? HTTPURLResponse,
      [200, 206].contains(http.statusCode),
      let size = try? location.resourceValues(forKeys: [.fileSizeKey]).fileSize,
      entry.permits(http.url, bytes: size, mime: http.mimeType)
    else { return }
    do {
      try FileManager.default.moveItem(at: location, to: output)
      valid = true
    } catch { valid = false }
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    session.finishTasksAndInvalidate()
    finish(
      valid && error == nil,
      (error as NSError?)?.userInfo["NSURLSessionDownloadTaskResumeData"] as? Data)
  }
}
