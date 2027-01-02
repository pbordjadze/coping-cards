// Asks Apple's own loader whether a still and a movie are one Live Photo, and what it finds in the movie:
//     swiftc -o verify main.swift && ./verify "Moonlit lake.JPG" "Moonlit lake.MOV"
// It can't say whether the Lock Screen will move it: only a phone can.
import AVFoundation
import AppKit
import Photos

let urls = CommandLine.arguments.dropFirst().map { URL(fileURLWithPath: $0) }
guard urls.count == 2 else { print("usage: verify <still> <movie>"); exit(2) }

let film = AVURLAsset(url: urls[1])
let tracks = try await film.load(.tracks)
for track in tracks {
  let (size, rate, range, formats) = try await track.load(.naturalSize, .nominalFrameRate, .timeRange, .formatDescriptions)
  let names = track.mediaType == .metadata ? (formats.first.flatMap { CMMetadataFormatDescriptionGetIdentifiers($0) as? [String] } ?? []) : []
  print(track.mediaType.rawValue, size, rate, "from", range.start.seconds, "for", range.duration.seconds, names)
}
for item in try await film.load(.metadata) where item.identifier == .quickTimeMetadataContentIdentifier {
  print("named", try await item.load(.stringValue) ?? "nothing")
}

let photo: PHLivePhoto? = await withCheckedContinuation { go in
  PHLivePhoto.request(withResourceFileURLs: urls, placeholderImage: nil, targetSize: .zero, contentMode: .aspectFit) { photo, info in
    if info[PHLivePhotoInfoIsDegradedKey] as? Bool == true { return }
    if let error = info[PHLivePhotoInfoErrorKey] { print("error:", error) }
    go.resume(returning: photo)
  }
}
print(photo.map { "a Live Photo, \($0.size)" } ?? "NOT a Live Photo")
exit(photo == nil ? 1 : 0)
