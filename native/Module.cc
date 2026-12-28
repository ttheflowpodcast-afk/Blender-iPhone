#include <Python.h>
#include "Queue.cc"

static PyObject *receive(PyObject *, PyObject *) {
  auto m = studio_next();
  if (!m.id) Py_RETURN_NONE;
  return Py_BuildValue("(Ks)", static_cast<unsigned long long>(m.id),m.payload.c_str());
}
static PyObject *cancelled(PyObject *, PyObject *args) {
  unsigned long long token;
  if (!PyArg_ParseTuple(args,"K",&token)) return nullptr;
  return PyBool_FromLong(studio_stopped(token));
}
static PyObject *complete(PyObject *, PyObject *args) {
  unsigned long long token;
  const char *result;
  if (!PyArg_ParseTuple(args,"Ks",&token,&result)) return nullptr;
  return PyBool_FromLong(studio_finish(token,result));
}
static PyMethodDef commands[] = {
  {"receive",receive,METH_NOARGS,nullptr},
  {"cancelled",cancelled,METH_VARARGS,nullptr},
  {"complete",complete,METH_VARARGS,nullptr},
  {nullptr,nullptr,0,nullptr}
};
static PyModuleDef definition = {
  PyModuleDef_HEAD_INIT,"_phone_studio",nullptr,-1,commands,nullptr,nullptr,nullptr,nullptr
};
PyMODINIT_FUNC PyInit__phone_studio() {return PyModule_Create(&definition);}
