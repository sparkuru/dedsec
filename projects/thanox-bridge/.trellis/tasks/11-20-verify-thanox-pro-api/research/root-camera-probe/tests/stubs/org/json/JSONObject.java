package org.json;

import java.util.HashMap;
import java.util.Iterator;
import java.util.Map;

public final class JSONObject {
    public static final Object NULL = new Object();
    private final Map<String, Object> values = new HashMap<>();

    public JSONObject put(String name, Object value) {
        values.put(name, value);
        return this;
    }

    public Object get(String name) {
        if (!values.containsKey(name)) throw new IllegalArgumentException("missing " + name);
        return values.get(name);
    }

    public Iterator<String> keys() {
        return values.keySet().iterator();
    }
}
