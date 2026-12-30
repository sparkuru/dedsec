package im.majo.ctos;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import java.io.File;
import java.io.FileNotFoundException;
import java.util.concurrent.atomic.AtomicInteger;

/** Test APK provider with cross-process read counts for external import checks. */
public final class ApkSwitchFixtureProvider extends ContentProvider {
    private final AtomicInteger reads = new AtomicInteger();

    @Override public boolean onCreate() { return true; }

    private File apk() { return new File(getContext().getApplicationInfo().sourceDir); }

    @Override public String getType(Uri uri) {
        reads.incrementAndGet();
        return "application/vnd.android.package-archive";
    }

    @Override public Cursor query(Uri uri, String[] projection, String selection,
            String[] selectionArgs, String sortOrder) {
        reads.incrementAndGet();
        String[] columns = projection == null
                ? new String[] {OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE} : projection;
        MatrixCursor cursor = new MatrixCursor(columns);
        MatrixCursor.RowBuilder row = cursor.newRow();
        for (String column : columns) {
            if (OpenableColumns.DISPLAY_NAME.equals(column)) row.add("fixture.apk");
            else if (OpenableColumns.SIZE.equals(column)) row.add(apk().length());
            else row.add(null);
        }
        return cursor;
    }

    @Override public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        reads.incrementAndGet();
        if (!"r".equals(mode)) throw new FileNotFoundException("Read-only APK fixture");
        return ParcelFileDescriptor.open(apk(), ParcelFileDescriptor.MODE_READ_ONLY);
    }

    @Override public Bundle call(String method, String arg, Bundle extras) {
        if (!"readCount".equals(method)) throw new IllegalArgumentException("Unknown fixture call");
        Bundle result = new Bundle();
        result.putInt("reads", reads.get());
        return result;
    }

    @Override public Uri insert(Uri uri, ContentValues values) {
        throw new UnsupportedOperationException();
    }

    @Override public int delete(Uri uri, String selection, String[] selectionArgs) {
        throw new UnsupportedOperationException();
    }

    @Override public int update(Uri uri, ContentValues values, String selection, String[] selectionArgs) {
        throw new UnsupportedOperationException();
    }
}
