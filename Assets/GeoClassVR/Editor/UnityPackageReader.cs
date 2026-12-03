using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;

namespace GeoClassVR.EditorTools
{
    /// <summary>
    /// Unpacks a .unitypackage straight into the project, synchronously. In batch mode AssetDatabase.ImportPackage only
    /// queues the import, and -quit ends the Editor before it runs, so the next command would not find the assets.
    ///
    /// A .unitypackage is a gzipped tar with one folder per asset GUID, holding <c>pathname</c> (the project path),
    /// <c>asset</c> (the file, absent for a folder) and <c>asset.meta</c> (which keeps the GUID, so references hold).
    /// </summary>
    public static class UnityPackageReader
    {
        public static int Extract(string package, string projectRoot)
        {
            var entries = new Dictionary<string, Dictionary<string, byte[]>>();
            using (var gzip = new GZipStream(File.OpenRead(package), CompressionMode.Decompress))
            {
                foreach (var (name, data) in Tar(gzip))
                {
                    var parts = name.TrimStart('.', '/').Split('/');
                    if (parts.Length != 2 || parts[1].Length == 0) continue;
                    if (!entries.TryGetValue(parts[0], out var files)) entries[parts[0]] = files = new Dictionary<string, byte[]>();
                    files[parts[1]] = data;
                }
            }

            var written = 0;
            foreach (var files in entries.Values)
            {
                if (!files.TryGetValue("pathname", out var pathBytes)) continue;
                var path = Encoding.UTF8.GetString(pathBytes).Split('\n')[0].Trim();
                // Only into Assets/, never elsewhere on disk.
                if (!path.StartsWith("Assets/", StringComparison.Ordinal) || path.Contains("..")) continue;
                var target = Path.Combine(projectRoot, path);
                if (files.TryGetValue("asset", out var asset))
                {
                    Directory.CreateDirectory(Path.GetDirectoryName(target));
                    File.WriteAllBytes(target, asset);
                    written++;
                }
                else
                {
                    Directory.CreateDirectory(target);
                }
                if (files.TryGetValue("asset.meta", out var meta)) File.WriteAllBytes(target + ".meta", meta);
            }
            return written;
        }

        /// <summary>The regular files of a tar stream, with GNU long names and PAX paths.</summary>
        static IEnumerable<(string name, byte[] data)> Tar(Stream stream)
        {
            var header = new byte[512];
            string longName = null;
            while (ReadFully(stream, header, 512))
            {
                if (Array.TrueForAll(header, b => b == 0)) yield break;
                var name = Field(header, 0, 100);
                var prefix = Field(header, 345, 155);
                if (prefix.Length > 0) name = prefix + "/" + name;
                var size = Convert.ToInt64(Field(header, 124, 12).Trim().PadLeft(1, '0'), 8);
                var type = (char)header[156];
                var data = new byte[size];
                if (!ReadFully(stream, data, (int)size)) yield break;
                var padding = (int)((512 - size % 512) % 512);
                if (padding > 0) ReadFully(stream, new byte[padding], padding);

                if (type == 'L') { longName = Encoding.UTF8.GetString(data).TrimEnd('\0'); continue; }
                if (type == 'x')
                {
                    foreach (var record in Encoding.UTF8.GetString(data).Split('\n'))
                    {
                        var at = record.IndexOf(" path=", StringComparison.Ordinal);
                        if (at >= 0) longName = record.Substring(at + 6);
                    }
                    continue;
                }
                if (longName != null) { name = longName; longName = null; }
                if (type == '0' || type == '\0') yield return (name, data);
            }
        }

        static string Field(byte[] header, int offset, int length)
        {
            var end = Array.IndexOf(header, (byte)0, offset, length);
            return Encoding.UTF8.GetString(header, offset, (end < 0 ? offset + length : end) - offset);
        }

        static bool ReadFully(Stream stream, byte[] buffer, int count)
        {
            var read = 0;
            while (read < count)
            {
                var n = stream.Read(buffer, read, count - read);
                if (n == 0) return false;
                read += n;
            }
            return true;
        }
    }
}
