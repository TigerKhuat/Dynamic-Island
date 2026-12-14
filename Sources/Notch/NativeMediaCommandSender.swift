import Darwin
import Foundation

protocol MediaCommandSending: Sendable {
    func send(_ action: MediaAction) -> Bool
}

/// The library and function pointer are immutable; each invocation runs on the
/// service's background task. Keeping self alive also keeps the library loaded.
final class NativeMediaCommandSender: MediaCommandSending, @unchecked Sendable {
    private typealias SendCommand = @convention(c) (Int32, CFDictionary?) -> Bool
    private let library: UnsafeMutableRawPointer
    private let sendCommand: SendCommand

    init?() {
        guard let library = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW) else { return nil }
        guard let symbol = dlsym(library, "MRMediaRemoteSendCommand") else {
            dlclose(library)
            return nil
        }
        self.library = library
        sendCommand = unsafeBitCast(symbol, to: SendCommand.self)
    }

    deinit { dlclose(library) }

    func send(_ action: MediaAction) -> Bool {
        // A true result means accepted for dispatch, not that the new track has
        // finished loading. Never retry an accepted next/previous command.
        sendCommand(Int32(action.rawValue), nil)
    }
}
