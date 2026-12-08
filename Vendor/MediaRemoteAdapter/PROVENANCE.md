# MediaRemote Adapter

Source: https://github.com/ungive/mediaremote-adapter

Pinned revision: `9e9dcbe4f05e322a35e818c256b3e960c3a74f28`

The `src`, `include`, and `bin` directories are unmodified upstream sources.
The original license and README are included. `scripts/build-media.sh` builds
the framework with Apple's clang, without requiring CMake or downloading binaries.
Notch starts the upstream Perl entry point as a local child process and consumes
its Now Playing JSON stream. No browser history, credentials, or audio is read.

The adapter uses private MediaRemote APIs, whose availability may change with
macOS updates. This local utility is not intended for Mac App Store submission.
