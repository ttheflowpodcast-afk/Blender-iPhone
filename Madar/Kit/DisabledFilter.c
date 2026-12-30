// SPDX-License-Identifier: GPL-3.0-or-later
// The pinned executable imports a filter even for CPU rendering with it disabled.
// Declare the device unavailable at the ABI boundary. Never create a handle,
// run a filter, supply a replacement result, or load a plugin.
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
typedef void *Handle;
typedef bool (*Progress)(void *,double);
int oidnGetNumPhysicalDevices(void){return 0;}
bool oidnIsMetalDeviceSupported(void *device){return false;}
bool oidnGetPhysicalDeviceBool(int id,const char *name){return false;}
int oidnGetPhysicalDeviceInt(int id,const char *name){return 0;}
const void *oidnGetPhysicalDeviceData(int id,const char *name,size_t *size){
  if(size)*size=0;
  return NULL;
}
Handle oidnNewDevice(int type){return NULL;}
Handle oidnNewDeviceByID(int id){return NULL;}
bool oidnGetDeviceBool(Handle handle,const char *name){return false;}
int oidnGetDeviceError(Handle handle,const char **message){
  if(message)*message="Unsupported device";
  return 5;
}
void oidnSetDeviceBool(Handle device,const char *name,bool value){}
void oidnCommitDevice(Handle device){}
void oidnReleaseDevice(Handle device){}
Handle oidnNewBufferWithStorage(Handle d,size_t bytes,int storage){return NULL;}
Handle oidnNewSharedBuffer(Handle d,void *data,size_t bytes){return NULL;}
int oidnGetBufferStorage(Handle b){return 0;}
void oidnReadBuffer(Handle b,size_t off,size_t n,void *dst){}
void oidnWriteBuffer(Handle b,size_t off,size_t n,const void *src){}
void oidnReleaseBuffer(Handle b){}
Handle oidnNewFilter(Handle d,const char *name){return NULL;}
void oidnSetFilterBool(Handle f,const char *name,bool value){}
void oidnSetFilterInt(Handle f,const char *name,int value){}
void oidnSetFilterProgressMonitorFunction(Handle f,Progress p,void *user){}
void oidnSetFilterImage(Handle f,const char *name,Handle b,int format,size_t w,size_t h,size_t o,size_t p,size_t r){}
void oidnSetSharedFilterImage(Handle f,const char *name,void *data,int format,size_t w,size_t h,size_t o,size_t p,size_t r){}
void oidnSetSharedFilterData(Handle f,const char *name,void *data,size_t bytes){}
void oidnCommitFilter(Handle f){}
void oidnExecuteFilter(Handle f){}
void oidnExecuteFilterAsync(Handle f){}
void oidnReleaseFilter(Handle f){}
