#include <Python/Python.h>
#include "pybridge.h"
#include <stdlib.h>
#include <string.h>

static char *copy(const char *text) { return strdup(text ? text : "lỗi không rõ"); }

char *pybridge_start(const char *home, const char *executable, const char *cache, const char *const *paths, int count) {
    PyPreConfig before;
    PyPreConfig_InitIsolatedConfig(&before);
    before.utf8_mode = 1;
    PyStatus status = Py_PreInitialize(&before);
    if (PyStatus_Exception(status)) return copy(status.err_msg);

    PyConfig config;
    PyConfig_InitIsolatedConfig(&config);
    config.install_signal_handlers = 0;
    config.site_import = 0;
    config.write_bytecode = 1;
    config.module_search_paths_set = 1;
    status = PyConfig_SetBytesString(&config, &config.home, home);
    // Python trên iOS tìm thư viện nhị phân cạnh file chạy của app.
    if (!PyStatus_Exception(status)) status = PyConfig_SetBytesString(&config, &config.executable, executable);
    if (!PyStatus_Exception(status)) status = PyConfig_SetBytesString(&config, &config.pycache_prefix, cache);
    for (int i = 0; i < count && !PyStatus_Exception(status); i++) {
        wchar_t *wide = Py_DecodeLocale(paths[i], NULL);
        if (!wide) { PyConfig_Clear(&config); return copy("đường dẫn không đọc được"); }
        status = PyWideStringList_Append(&config.module_search_paths, wide);
        PyMem_RawFree(wide);
    }
    if (!PyStatus_Exception(status)) status = Py_InitializeFromConfig(&config);
    PyConfig_Clear(&config);
    if (PyStatus_Exception(status)) return copy(status.err_msg);
    PyEval_SaveThread(); // nhả khoá để luồng khác gọi được
    return NULL;
}

static char *problem(void) {
    PyObject *error = PyErr_GetRaisedException();
    if (!error) return copy(NULL);
    PyObject *text = PyObject_Str(error);
    PyObject *full = !text ? NULL : PyUnicode_FromFormat("%s: %U", Py_TYPE(error)->tp_name, text);
    char *out = copy(full ? PyUnicode_AsUTF8(full) : NULL);
    Py_XDECREF(full);
    Py_XDECREF(text);
    Py_DECREF(error);
    PyErr_Clear();
    return out;
}

char *pybridge_call(const char *module, const char *function, const char *argument, int *failed) {
    PyGILState_STATE lock = PyGILState_Ensure();
    char *out = NULL;
    *failed = 1;
    PyObject *home = PyImport_ImportModule(module);
    PyObject *result = home ? PyObject_CallMethod(home, function, "s", argument) : NULL;
    const char *text = result ? PyUnicode_AsUTF8(result) : NULL;
    if (text) {
        out = copy(text);
        *failed = 0;
    } else {
        out = problem();
    }
    Py_XDECREF(result);
    Py_XDECREF(home);
    PyGILState_Release(lock);
    return out;
}

void pybridge_free(char *text) { free(text); }
