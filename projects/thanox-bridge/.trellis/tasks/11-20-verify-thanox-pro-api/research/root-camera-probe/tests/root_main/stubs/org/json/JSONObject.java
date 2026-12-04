package org.json;

import java.util.LinkedHashMap;
import java.util.Map;

/** Minimal in-memory stand-in for the fields used by the Root entry point. */
public final class JSONObject {
    private static final Map<String, Map<String, Object>> snapshots = new LinkedHashMap<>();
    private final Map<String, Object> values = new LinkedHashMap<>();

    public JSONObject() {}

    public JSONObject(String previous) {
        Map<String, Object> snapshot = snapshots.get(previous);
        if (snapshot == null) throw new IllegalArgumentException("unknown snapshot");
        values.putAll(snapshot);
    }

    public JSONObject put(String name, Object value) {
        values.put(name, value);
        return this;
    }

    public int optInt(String name, int fallback) {
        Object value = values.get(name);
        return value instanceof Number ? ((Number) value).intValue() : fallback;
    }

    public JSONObject getJSONObject(String name) {
        return (JSONObject) values.get(name);
    }

    public boolean getBoolean(String name) {
        return (Boolean) values.get(name);
    }

    @Override
    public String toString() {
        StringBuilder out = new StringBuilder("{");
        for (Map.Entry<String, Object> entry : values.entrySet()) {
            if (out.length() > 1) out.append(',');
            out.append('"').append(entry.getKey()).append("\":");
            Object value = entry.getValue();
            if (value instanceof String) {
                out.append('"').append(((String) value).replace("\\", "\\\\")
                        .replace("\"", "\\\"")).append('"');
            } else {
                out.append(value);
            }
        }
        String serialized = out.append('}').toString();
        snapshots.put(serialized, new LinkedHashMap<>(values));
        return serialized;
    }
}
