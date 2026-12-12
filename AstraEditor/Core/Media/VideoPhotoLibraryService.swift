import Foundation
import Photos

enum VideoPhotoLibraryError: LocalizedError {
    case missingFile
    case authorizationDenied
    case assetCreationFailed

    var errorDescription: String? {
        switch self {
        case .missingFile:
            return "The rendered video file no longer exists."
        case .authorizationDenied:
            return "Astra does not have permission to add videos to Photos. Enable Add Photos Only access in Settings."
        case .assetCreationFailed:
            return "Photos could not create an asset from the rendered video."
        }
    }
}

enum VideoPhotoLibraryService {
    static func saveVideo(at url: URL) async throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw VideoPhotoLibraryError.missingFile
        }

        let authorization = await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                continuation.resume(returning: status)
            }
        }
        guard authorization == .authorized else {
            throw VideoPhotoLibraryError.authorizationDenied
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            } completionHandler: { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: error ?? VideoPhotoLibraryError.assetCreationFailed)
                }
            }
        }
    }
}
