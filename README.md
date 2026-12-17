# Kstor

Kstor is a customized build of KeePass Password Safe 2.62 for Windows,
targeting .NET Framework 4.8. It is not an official KeePass release.

## Changes

- Application and assembly name: Kstor.
- Executable and application icon: the second icon group from the local
  KeePass-ICONS.exe file.
- Separate Windows mutex names, IPC message identifier and IPC temporary-file
  prefix, allowing Kstor and KeePass to run alongside each other.
- LimitToSingleInstance remains true by default: launching Kstor again
  activates the existing Kstor instance.

## Build

Use the VS Code task **Build Kstor Windows Portable**. The build script is
[BuildKstorPortable.ps1](WorkFolder/Build/BuildKstorPortable.ps1).

The current build uses Windows .NET Framework MSBuild and .NET Framework 4.8
reference assemblies under
`WorkFolder/.build-tools/net48-reference-assemblies/build/.NETFramework/v4.8`.
Reference assemblies are local prerequisites and are not committed.

If KeePass-ICONS.exe exists in the repository root, the script extracts its
second icon group; an alternative source can be supplied using IconSource.
Otherwise, it uses the included Kstor.ico without requiring the source EXE.
This source executable is not committed. The extracted Kstor.ico is included
with the source project; redistribution rights for the custom icon have been
confirmed by the project owner.

Output: `WorkFolder/dist/Kstor-2.62-Portable-Isolated/` and the corresponding
ZIP archive. Build outputs are not committed; distribute them as release
assets instead.

Files with the `.pdb` extension contain debugging symbols. They are not
required to run Kstor and can be deleted from the portable folder; without them,
debuggers have less information when diagnosing crashes.

The script verifies assembly identity, mutex/IPC identifiers, the single-instance
default, both icons, portable configuration, cryptographic self-tests and an
encrypted KDBX save/open round trip. It does not verify interactive GUI behavior.

## Releases

- [Kstor 2.62 release notes](Releases/v2.62-kstor.md)
- [Download Kstor 2.62 for Windows](https://github.com/alef-us/Kstor/releases/tag/v2.62-kstor)

## License

KeePass is copyright Dominik Reichl and contributors and is licensed under
the GNU General Public License, version 2 or later. Existing attribution and
license notices are retained. See [License.txt](WorkFolder/Docs/License.txt).

Password databases, private key files, personal signing certificates, local
build tools and temporary build files are excluded from version control.
The two original public PFX files from the KeePass source distribution are
retained for compatibility with the upstream projects. The portable build
disables strong-name signing and does not carry an Authenticode signature.