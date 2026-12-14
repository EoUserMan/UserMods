package dev.allofus.fusioncore.tools;

import android.content.Context;
import android.util.Log;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/** Installs only DLLs explicitly imported by the user into FusionCore's BepInEx plugins folder. */
public final class UserModsModsManager {
    private static final String TAG = "UserModsMods";
    private static final long MAX_DLL_BYTES = 128L * 1024L * 1024L;

    private UserModsModsManager() {}

    public static Set<String> install(Context context, File bepInExDir,
                                      List<String> selectedMods, List<String> importedPaths) {
        Set<String> installed = new HashSet<>();
        File plugins = new File(bepInExDir, "plugins");
        if (!plugins.isDirectory() && !plugins.mkdirs()) {
            Log.e(TAG, "Could not create BepInEx/plugins: " + plugins);
            return installed;
        }

        File allowedRoot = new File(context.getFilesDir(), "app_flutter/eouserloader/imported-mods");
        try {
            allowedRoot = allowedRoot.getCanonicalFile();
        } catch (IOException e) {
            Log.e(TAG, "Could not resolve imported DLL directory", e);
            return installed;
        }

        if (selectedMods != null) {
            for (String name : selectedMods) {
                Log.i(TAG, "Profile requested built-in mod: " + name
                        + ". A packaged Android DLL is required before it can load.");
            }
        }

        if (importedPaths == null) return installed;
        for (String rawPath : importedPaths) {
            if (rawPath == null || rawPath.trim().isEmpty()) continue;
            try {
                File source = new File(rawPath).getCanonicalFile();
                String root = allowedRoot.getPath() + File.separator;
                if (!source.getPath().startsWith(root) || !source.isFile()) {
                    Log.w(TAG, "Rejected imported DLL outside UserMods import folder: " + rawPath);
                    continue;
                }
                String name = source.getName();
                if (!name.toLowerCase(Locale.ROOT).endsWith(".dll")
                        || !name.matches("[A-Za-z0-9._-]{1,120}")) {
                    Log.w(TAG, "Rejected invalid DLL filename: " + name);
                    continue;
                }
                long length = source.length();
                if (length <= 0 || length > MAX_DLL_BYTES) {
                    Log.w(TAG, "Rejected DLL with invalid size: " + name + " (" + length + ")");
                    continue;
                }
                if (!isManagedPeAssembly(source)) {
                    Log.w(TAG, "Rejected " + name + ": not a managed .NET/Mono PE assembly. Windows-native or invalid DLLs cannot be loaded by BepInEx Android.");
                    continue;
                }

                File target = new File(plugins, name);
                File temporary = new File(plugins, name + ".usermods-tmp");
                copy(source, temporary);
                if (target.exists() && !target.delete()) {
                    throw new IOException("Could not replace existing plugin " + target);
                }
                if (!temporary.renameTo(target)) {
                    temporary.delete();
                    throw new IOException("Could not move plugin into " + target);
                }
                installed.add(name);
                Log.i(TAG, "USERMODS_PLUGIN_INSTALLED name=" + name
                        + " bytes=" + target.length() + " sha256=" + sha256(target));
            } catch (Exception e) {
                Log.e(TAG, "Failed to install imported DLL: " + rawPath, e);
            }
        }
        Log.i(TAG, "Imported DLL installation finished. verified=" + installed.size());
        return installed;
    }

    private static boolean isManagedPeAssembly(File file) throws IOException {
        try (InputStream in = new FileInputStream(file)) {
            byte[] head = new byte[4096];
            int read = in.read(head);
            if (read < 256 || head[0] != 'M' || head[1] != 'Z') return false;
            int pe = le32(head, 0x3c);
            if (pe < 0 || pe + 256 > read || head[pe] != 'P' || head[pe + 1] != 'E'
                    || head[pe + 2] != 0 || head[pe + 3] != 0) return false;
            int optional = pe + 24;
            int magic = le16(head, optional);
            int dataDirectory = magic == 0x10b ? optional + 96 : magic == 0x20b ? optional + 112 : -1;
            if (dataDirectory < 0 || dataDirectory + (14 * 8) + 8 > read) return false;
            int clrRva = le32(head, dataDirectory + (14 * 8));
            int clrSize = le32(head, dataDirectory + (14 * 8) + 4);
            return clrRva != 0 && clrSize >= 0x48;
        }
    }

    private static int le16(byte[] b, int p) {
        return (b[p] & 0xff) | ((b[p + 1] & 0xff) << 8);
    }

    private static int le32(byte[] b, int p) {
        return (b[p] & 0xff) | ((b[p + 1] & 0xff) << 8)
                | ((b[p + 2] & 0xff) << 16) | (b[p + 3] << 24);
    }

    private static void copy(File source, File target) throws IOException {
        try (InputStream in = new FileInputStream(source);
             OutputStream out = new FileOutputStream(target, false)) {
            byte[] buffer = new byte[64 * 1024];
            int count;
            while ((count = in.read(buffer)) != -1) out.write(buffer, 0, count);
            out.flush();
        }
    }

    private static String sha256(File file) throws Exception {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        try (InputStream in = new FileInputStream(file)) {
            byte[] buffer = new byte[64 * 1024];
            int count;
            while ((count = in.read(buffer)) != -1) digest.update(buffer, 0, count);
        }
        StringBuilder result = new StringBuilder();
        for (byte b : digest.digest()) result.append(String.format(Locale.ROOT, "%02x", b));
        return result.toString();
    }
}
