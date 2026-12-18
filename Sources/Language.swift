import Foundation

let finderLocale = Locale(identifier: "en_US")

func fileCount(_ count: Int) -> String {
  count.formatted(.number.locale(finderLocale)) + (count == 1 ? " file" : " files")
}

func fileSize(_ bytes: Int64) -> String {
  bytes.formatted(.byteCount(style: .file).locale(finderLocale))
}
