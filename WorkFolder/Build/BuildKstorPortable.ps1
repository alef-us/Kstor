param(
    [string]$BuildDirectory = $PSScriptRoot,
    [string]$IconSource,
    [string]$OutputName = 'Kstor-2.62-Portable',
    [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $BuildDirectory '..'))
if (-not $IconSource) { $IconSource = Join-Path $root '..\KeePass-ICONS.exe' }

if (-not ('KstorIconResources' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;

public static class KstorIconResources
{
    private delegate bool EnumName(IntPtr module, IntPtr type, IntPtr name, IntPtr parameter);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr LoadLibraryEx(string path, IntPtr file, uint flags);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool FreeLibrary(IntPtr module);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool EnumResourceNames(IntPtr module, IntPtr type, EnumName callback, IntPtr parameter);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr FindResource(IntPtr module, IntPtr name, IntPtr type);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr LoadResource(IntPtr module, IntPtr resource);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint SizeofResource(IntPtr module, IntPtr resource);
    [DllImport("kernel32.dll")]
    private static extern IntPtr LockResource(IntPtr resource);

    private static byte[] ReadResource(IntPtr module, IntPtr name, int type)
    {
        IntPtr resource = FindResource(module, name, new IntPtr(type));
        if (resource == IntPtr.Zero) throw new InvalidOperationException("Icon resource not found.");
        uint size = SizeofResource(module, resource);
        IntPtr data = LockResource(LoadResource(module, resource));
        if (data == IntPtr.Zero || size == 0) throw new InvalidOperationException("Cannot read icon resource.");
        byte[] bytes = new byte[checked((int)size)];
        Marshal.Copy(data, bytes, 0, bytes.Length);
        return bytes;
    }

    public static byte[] Extract(string path, int ordinal)
    {
        IntPtr module = LoadLibraryEx(path, IntPtr.Zero, 2);
        if (module == IntPtr.Zero) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
        try
        {
            byte[] group = null;
            int count = 0;
            EnumName callback = delegate(IntPtr handle, IntPtr type, IntPtr name, IntPtr parameter)
            {
                ++count;
                if (count == ordinal) group = ReadResource(handle, name, 14);
                return true;
            };
            if (!EnumResourceNames(module, new IntPtr(14), callback, IntPtr.Zero))
                throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            if (group == null) throw new InvalidOperationException("Requested icon group does not exist.");
            ushort images = BitConverter.ToUInt16(group, 4);
            List<byte[]> payloads = new List<byte[]>();
            using (MemoryStream stream = new MemoryStream())
            using (BinaryWriter writer = new BinaryWriter(stream))
            {
                writer.Write((ushort)0);
                writer.Write((ushort)1);
                writer.Write(images);
                uint offset = (uint)(6 + images * 16);
                for (int index = 0; index < images; ++index)
                {
                    int entry = 6 + index * 14;
                    byte[] image = ReadResource(module, new IntPtr(BitConverter.ToUInt16(group, entry + 12)), 3);
                    writer.Write(group, entry, 8);
                    writer.Write((uint)image.Length);
                    writer.Write(offset);
                    offset += (uint)image.Length;
                    payloads.Add(image);
                }
                foreach (byte[] image in payloads) writer.Write(image);
                return stream.ToArray();
            }
        }
        finally { FreeLibrary(module); }
    }
}
'@
}

$iconPath = Join-Path $root 'KeePass\Kstor.ico'
if (Test-Path -LiteralPath $IconSource) {
    $iconBytes = [KstorIconResources]::Extract([IO.Path]::GetFullPath($IconSource), 2)
    [IO.File]::WriteAllBytes($iconPath, $iconBytes)
} else {
    if (-not (Test-Path -LiteralPath $iconPath)) { throw 'Neither icon source executable nor Kstor.ico exists' }
    $iconBytes = [IO.File]::ReadAllBytes($iconPath)
    Write-Output 'Using the Kstor.ico included in the source project.'
}
Add-Type -AssemblyName System.Drawing
$icon = New-Object Drawing.Icon($iconPath)
try { Write-Output ('Kstor icon: ' + $icon.Width + 'x' + $icon.Height) }
finally { $icon.Dispose() }

$references = Join-Path $root '.build-tools\net48-reference-assemblies\build'
$framework = Join-Path $references '.NETFramework\v4.8'
$output = Join-Path $root ('dist\' + $OutputName + '\')
$msbuild = Join-Path ([Environment]::GetFolderPath('Windows')) 'Microsoft.NET\Framework\v4.0.30319\MSBuild.exe'
if (-not $SkipBuild) {
    & $msbuild (Join-Path $root 'KeePass\KeePass_N48.csproj') /t:Rebuild /p:Configuration=Release /p:Platform=AnyCPU /p:SignAssembly=false /p:PostBuildEvent= ('/p:TargetFrameworkRootPath=' + $references) ('/p:FrameworkPathOverride=' + $framework) ('/p:OutputPath=' + $output) /verbosity:minimal /nologo
    if ($LASTEXITCODE -ne 0) { throw ('Windows build failed: ' + $LASTEXITCODE) }
}

Copy-Item -LiteralPath (Join-Path $root 'Ext\KeePass.config.xml') -Destination (Join-Path $output 'Kstor.config.xml')
Copy-Item -LiteralPath (Join-Path $root 'Ext\KeePass.exe.config') -Destination (Join-Path $output 'Kstor.exe.config')
$runtimePath = Join-Path $output 'Kstor.exe.config'
[xml]$runtime = Get-Content -LiteralPath $runtimePath
$identity = $runtime.GetElementsByTagName('assemblyIdentity')[0]
$identity.SetAttribute('name', 'Kstor')
$identity.SetAttribute('publicKeyToken', 'null')
$runtime.Save($runtimePath)
Copy-Item -LiteralPath (Join-Path $root 'Docs\License.txt') -Destination $output -Force
Copy-Item -LiteralPath (Join-Path $root 'Ext\XSL') -Destination $output -Recurse -Force

$exe = Join-Path $output 'Kstor.exe'
$compiledIcon = [KstorIconResources]::Extract($exe, 1)
if ([Convert]::ToBase64String($compiledIcon) -cne [Convert]::ToBase64String($iconBytes)) { throw 'Compiled EXE icon differs from source group 2' }
$assembly = [Reflection.Assembly]::LoadFile($exe)
if ($assembly.GetName().Name -ne 'Kstor' -or $assembly.GetName().Version.ToString() -ne '2.62.0.0') { throw 'Unexpected assembly identity' }
$defs = $assembly.GetType('KeePassLib.PwDefs', $true)
foreach ($field in @('ProductName', 'ShortProductName')) {
    if ($defs.GetField($field).GetValue($null) -ne 'Kstor') { throw ('Unexpected ' + $field) }
}
$appDefs = $assembly.GetType('KeePass.App.AppDefs', $true)
if ($appDefs.GetField('MutexName').GetValue($null) -ne 'KstorAppMutex' -or $appDefs.GetField('MutexNameGlobal').GetValue($null) -ne 'KstorAppMutexEx') { throw 'Unexpected Kstor mutex names' }
$privateStatic = [Reflection.BindingFlags]'Static,NonPublic'
if ($assembly.GetType('KeePass.Program', $true).GetField('StrWndMsgID', $privateStatic).GetRawConstantValue() -ne '3CA35F862F7B4BEBB284993A829E6D41') { throw 'Unexpected Windows IPC identifier' }
if ($assembly.GetType('KeePass.Util.IpcUtilEx', $true).GetField('IpcMsgFilePreID', $privateStatic).GetRawConstantValue() -ne 'KstorIPC-') { throw 'Unexpected IPC file prefix' }
if (-not $assembly.CreateInstance('KeePass.App.Configuration.AceIntegration').LimitToSingleInstance) { throw 'Single-instance default is not true' }
$resources = $assembly.GetType('KeePass.Properties.Resources', $true)
$appIcon = $resources.GetProperty('KeePass', [Reflection.BindingFlags]'Static,Public,NonPublic').GetValue($null, $null)
$iconStream = New-Object IO.MemoryStream
try {
    $appIcon.Save($iconStream)
    if ([Convert]::ToBase64String($iconStream.ToArray()) -cne [Convert]::ToBase64String($iconBytes)) { throw 'Application resource icon differs from source group 2' }
} finally { $iconStream.Dispose() }
$assembly.GetType('KeePassLib.Cryptography.SelfTest', $true).GetMethod('Perform', [Reflection.BindingFlags]'Public,NonPublic,Static').Invoke($null, $null)
[xml]$config = Get-Content -LiteralPath (Join-Path $output 'Kstor.config.xml')
if ($config.Configuration.Meta.PreferUserConfiguration -ne 'false') { throw 'Configuration is not portable' }
if ($null -ne $config.Configuration.Integration) { throw 'Unexpected integration override' }
$testPath = Join-Path $output 'build-verification.kdbx'
if (Test-Path -LiteralPath $testPath) { throw 'Verification file already exists' }
$io = $assembly.CreateInstance('KeePassLib.Serialization.IOConnectionInfo')
$io.Path = $testPath
$key = $assembly.CreateInstance('KeePassLib.Keys.CompositeKey')
$password = [Activator]::CreateInstance($assembly.GetType('KeePassLib.Keys.KcpPassword', $true), @('portable-build-verification'))
$key.AddUserKey($password)
$db = $assembly.CreateInstance('KeePassLib.PwDatabase')
try {
    $db.New($io, $key)
    $db.RootGroup.Name = 'Kstor Build Verification'
    $db.Save($null)
    $db.Close()
    $db.Open($io, $key, $null)
    if ($db.RootGroup.Name -ne 'Kstor Build Verification') { throw 'KDBX round trip failed' }
} finally {
    $db.Close()
    if (Test-Path -LiteralPath $testPath) { Remove-Item -LiteralPath $testPath }
}

$zipPath = Join-Path $root ('dist\' + $OutputName + '.zip')
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath }
[IO.Compression.ZipFile]::CreateFromDirectory($output.TrimEnd('\'), $zipPath, [IO.Compression.CompressionLevel]::Optimal, $true)
$zip = [IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    foreach ($required in @('Kstor.exe', 'Kstor.config.xml', 'Kstor.exe.config', 'License.txt')) {
        if (-not ($zip.Entries | Where-Object { $_.FullName.Replace('\', '/') -eq ($OutputName + '/' + $required) })) { throw ('Missing ZIP entry: ' + $required) }
    }
} finally { $zip.Dispose() }
Write-Output 'Kstor: identity, isolated mutex/IPC identifiers, single-instance default true, both icons, portable settings, cryptographic self-tests and encrypted KDBX round trip passed.'
Get-FileHash -LiteralPath $zipPath -Algorithm SHA256 | Format-List Path, Hash