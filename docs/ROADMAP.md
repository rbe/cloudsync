# Roadmap

The things to do. A row is a feature, a defect, or a question, and is not done. `r-record` deletes the row when the slice closes. Its number is never issued again. The proposal cell is a link or empty.

| Id | Kind | Title | Proposal |
| --- | --- | --- | --- |
| <a id="w-1"></a>W-1 | defect | `cloudsync setup` has no test. The command stops on any system but macOS, then downloads rclone from the internet, and it copies the script into the real `~/.local/bin`, so a test on Linux cannot run it. A test needs a change of the script that sets the system name and the download address. The test then proves the copy of the script, the fetch of rclone from a fake download, and the seed of the config files. | |
| <a id="w-2"></a>W-2 | feature | `cloudsync setup` checks the SHA-256 checksum of the downloaded rclone zip before it installs the file. The old board said that this waits until the project publishes. | [P-1](proposals/P-1.md) |
| <a id="w-3"></a>W-3 | defect | A job map path that starts with `~/` resolves to `$HOME/~/…`. The README lists `~/…` as a local path. The report is in the proposal. | [P-2](proposals/P-2.md) |
