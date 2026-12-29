package org.lieengine.lab;

import android.app.Activity;
import android.app.Fragment;
import android.content.ClipData;
import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.MediaStore;
import android.provider.OpenableColumns;
import android.database.Cursor;
import java.io.*;
import java.util.Arrays;
import java.util.zip.ZipFile;

/** Android handoff for an already closed and verified private benchmark ZIP. */
public final class LieDownloads {
    private static final String MIME = "application/zip";
    private static volatile String result = "";
    private LieDownloads() {}

    private static byte[] source(String path) throws IOException {
        File file = new File(path);
        long n = file.length();
        if (!file.getName().endsWith(".zip") || n < 22 || n > 8*1024*1024)
            throw new IOException("Invalid archive size");
        try (ZipFile zip = new ZipFile(file)) {
            if (zip.getEntry("RESUMEN.txt") == null || zip.getEntry("manifest.json") == null)
                throw new IOException("Not a LIE archive");
        }
        byte[] bytes = new byte[(int)n];
        try (DataInputStream in = new DataInputStream(new FileInputStream(file))) {
            in.readFully(bytes);
        }
        return bytes;
    }
    private static void write(ContentResolver cr, Uri dest, byte[] bytes) throws IOException {
        try (OutputStream out = cr.openOutputStream(dest,"w")) {
            if (out == null) throw new IOException("No output stream");
            out.write(bytes);
            out.flush();
        }
    }
    private static boolean matches(ContentResolver cr, Uri dest, byte[] bytes) throws IOException {
        try (InputStream stream = cr.openInputStream(dest)) {
            if (stream == null) return false;
            DataInputStream in = new DataInputStream(stream);
            byte[] copy = new byte[bytes.length];
            in.readFully(copy);
            return in.read() == -1 && Arrays.equals(copy, bytes);
        }
    }
    private static String title(ContentResolver cr, Uri uri, String fallback) {
        try (Cursor c = cr.query(uri, new String[]{OpenableColumns.DISPLAY_NAME},null,null,null)) {
            if (c != null && c.moveToFirst() && !c.isNull(0)) return c.getString(0);
        } catch (RuntimeException ignored) { }
        return fallback;
    }
    // No filesystem-wide access. Keep the row pending until byte-for-byte
    // verification has succeeded. Only remove a row created by this invocation.
    public static String publish(Activity activity, String path, String filename) {
        if (Build.VERSION.SDK_INT < 29 || activity == null) return "";
        ContentResolver cr = activity.getContentResolver();
        Uri row = null;
        boolean published = false;
        try {
            byte[] data = source(path);
            ContentValues meta = new ContentValues();
            meta.put(MediaStore.MediaColumns.DISPLAY_NAME, filename);
            meta.put(MediaStore.MediaColumns.MIME_TYPE, MIME);
            meta.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS+"/");
            meta.put(MediaStore.MediaColumns.IS_PENDING, 1);
            row = cr.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,meta);
            if (row == null) return "";
            write(cr,row,data);
            if (!matches(cr,row,data)) return "";
            meta.clear();
            meta.put(MediaStore.MediaColumns.IS_PENDING,0);
            if (cr.update(row,meta,null,null)!=1) return "";
            published = true;
            return row.toString()+"\n"+title(cr,row,filename);
        } catch (IOException | RuntimeException e) {
            return "";
        } finally {
            if (!published && row!=null) {
                try { cr.delete(row,null,null); } catch (RuntimeException ignored) { }
            }
        }
    }

    public static String poll() {
        String value=result;
        if (!value.isEmpty()) result="";
        return value;
    }
    // Opening the chooser never selects an app or a recipient.
    public static boolean share(final Activity activity, String uriText, String sourcePath) {
        if (activity == null || !uriText.startsWith("content://")) return false;
        final Uri uri=Uri.parse(uriText);
        try {
            if (!matches(activity.getContentResolver(),uri,source(sourcePath))) return false;
            activity.runOnUiThread(() -> {
                try {
                    Intent send=new Intent(Intent.ACTION_SEND);
                    send.setType(MIME);
                    send.setClipData(ClipData.newRawUri("LIE",uri));
                    send.putExtra(Intent.EXTRA_STREAM,uri);
                    send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    activity.startActivity(Intent.createChooser(send,"Compartir ZIP de LIE"));
                } catch (RuntimeException e) { result="share_error"; }
            });
            return true;
        } catch (IOException | RuntimeException e) { return false; }
    }

    // System document picker for older Android releases, custom folders
    // and OEMs that reject the automatic Downloads insertion.
    public static void saveAs(final Activity activity, final String path, final String name) {
        result="";
        activity.runOnUiThread(() -> {
            try {
                if (activity.getFragmentManager().findFragmentByTag("lie-zip") != null) return;
                DocumentPicker picker=new DocumentPicker();
                Bundle args=new Bundle();
                args.putString("path",path);
                args.putString("name",name);
                picker.setArguments(args);
                activity.getFragmentManager().beginTransaction().add(picker,"lie-zip").commit();
            } catch (RuntimeException e) { result="write_error"; }
        });
    }
    public static final class DocumentPicker extends Fragment {
        public DocumentPicker() {}
        @Override public void onCreate(Bundle state) {
            super.onCreate(state);
            if (state!=null) return;
            try {
                Intent intent=new Intent(Intent.ACTION_CREATE_DOCUMENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                intent.setType(MIME);
                intent.putExtra(Intent.EXTRA_TITLE,getArguments().getString("name"));
                startActivityForResult(intent,71);
            } catch (RuntimeException e) { finish("write_error"); }
        }
        private void finish(String value) {
            result=value;
            if (getFragmentManager()!=null) getFragmentManager().beginTransaction().remove(this).commitAllowingStateLoss();
        }
        @Override public void onActivityResult(int request,int code,Intent data) {
            if (request!=71) return;
            if (code!=Activity.RESULT_OK || data==null || data.getData()==null) {
                finish("cancelled");
                return;
            }
            final ContentResolver cr=getActivity().getContentResolver();
            final Uri dest=data.getData();
            final String path=getArguments().getString("path");
            final String name=getArguments().getString("name");
            getFragmentManager().beginTransaction().remove(this).commitAllowingStateLoss();
            new Thread(() -> {
                try {
                    write(cr,dest,source(path));
                    result="saved\n"+title(cr,dest,name);
                } catch (IOException | RuntimeException e) { result="write_error"; }
            },"LIE-zip-export").start();
        }
    }
}
