#ifndef __AUDIO_PIPE_HPP__
#define __AUDIO_PIPE_HPP__

#include <libwebsockets.h>

#include <atomic>
#include <list>
#include <mutex>
#include <queue>
#include <string>
#include <thread>
#include <unordered_map>

namespace drachtio {

class AudioPipe {
 public:
  enum LwsState_t {
    LWS_CLIENT_IDLE,
    LWS_CLIENT_CONNECTING,
    LWS_CLIENT_CONNECTED,
    LWS_CLIENT_FAILED,
    LWS_CLIENT_DISCONNECTING,
    LWS_CLIENT_DISCONNECTED
  };
  enum NotifyEvent_t {
    CONNECT_SUCCESS,
    CONNECT_FAIL,
    CONNECTION_DROPPED,
    CONNECTION_CLOSED_GRACEFULLY,
    BINARY
  };
  typedef void (*log_emit_function)(int level, const char* line);
  typedef void (*notifyHandler_t)(const char* sessionId, const char* bugname,
                                  NotifyEvent_t event, const char* message,
                                  const char* binary, size_t binary_len);

  struct lws_per_vhost_data {
    struct lws_context* context;
    struct lws_vhost* vhost;
    const struct lws_protocols* protocol;
  };

  static void initialize(const char* protocolName, int loglevel,
                         log_emit_function logger);
  static bool deinitialize();
  static bool lws_service_thread();

  // constructor
  AudioPipe(const char* uuid, const char* host, unsigned int port,
            const char* path, int sslFlags, size_t bufLen, size_t minFreespace,
            const char* username, const char* password, char* bugname,
            int bidirectional_audio, notifyHandler_t callback);
  ~AudioPipe();

  LwsState_t getLwsState(void) {
    return m_state.load();
  }  // BUG-20 fix: m_state is now atomic
  void connect(void);
  size_t binarySpaceAvailable(void) {
    return m_audio_buffer_max_len - m_audio_buffer_write_offset;
  }
  size_t binaryMinSpace(void) { return m_audio_buffer_min_freespace; }
  char* binaryWritePtr(void) {
    return (char*)m_audio_buffer + m_audio_buffer_write_offset;
  }
  void binaryWritePtrAdd(size_t len) { m_audio_buffer_write_offset += len; }
  void binaryWritePtrResetToZero(void) { m_audio_buffer_write_offset = 0; }
  void lockAudioBuffer(void) { m_audio_mutex.lock(); }
  void unlockAudioBuffer(void);
  bool hasBasicAuth(void) { return !m_username.empty() && !m_password.empty(); }

  void getBasicAuth(std::string& username, std::string& password) {
    username = m_username;
    password = m_password;
  }

  void do_graceful_shutdown();
  bool isGracefulShutdown(void) { return m_gracefulShutdown; }

  bool is_bidirectional_audio_stream() { return m_bidirectional_audio_stream; }

  bool close();

  // Reference-counted lifetime to eliminate the double-free between the LWS
  // close path and the FS session-cleanup path. The object is constructed with
  // refcount 1 (held by the FS/tech_pvt side). connect() adds a second ref held
  // by the LWS thread while the pipe is handed to it. Whichever owner releases
  // last deletes the object, so neither thread ever frees a pointer the other
  // is still using.
  void addRef(void) { m_refcount.fetch_add(1, std::memory_order_relaxed); }
  void release(void) {
    if (m_refcount.fetch_sub(1, std::memory_order_acq_rel) == 1) delete this;
  }

  // no default constructor or copying
  AudioPipe() = delete;
  AudioPipe(const AudioPipe&) = delete;
  void operator=(const AudioPipe&) = delete;

 private:
  static std::thread serviceThread;

  static int lws_callback(struct lws* wsi, enum lws_callback_reasons reason,
                          void* user, void* in, size_t len);
  static struct lws_context* context;
  static std::string protocolName;
  static std::mutex mutex_connects;
  static std::mutex mutex_disconnects;
  static std::mutex mutex_writes;
  static std::list<AudioPipe*> pendingConnects;
  static std::list<AudioPipe*> pendingDisconnects;
  static std::list<AudioPipe*> pendingWrites;
  static log_emit_function logger;

  static std::mutex mapMutex;
  static bool stopFlag;

  static AudioPipe* findAndRemovePendingConnect(struct lws* wsi);
  static AudioPipe* findPendingConnect(struct lws* wsi);
  static void addPendingConnect(AudioPipe* ap);
  static void addPendingDisconnect(AudioPipe* ap);
  static void addPendingWrite(AudioPipe* ap);
  static void removePendingConnect(AudioPipe* ap);
  static void removePendingDisconnect(AudioPipe* ap);
  static void removePendingWrite(AudioPipe* ap);
  static void processPendingConnects(lws_per_vhost_data* vhd);
  static void processPendingDisconnects(lws_per_vhost_data* vhd);
  static void processPendingWrites(void);

  bool connect_client(struct lws_per_vhost_data* vhd);

  std::atomic<LwsState_t>
      m_state;  // BUG-20 fix: use atomic to prevent data race across threads
  std::atomic<int> m_refcount;  // 2-owner refcount (FS side + LWS side)
  std::string m_uuid;
  std::string m_host;
  std::string m_bugname;
  unsigned int m_port;
  std::string m_path;
  std::mutex m_audio_mutex;
  int m_sslFlags;
  struct lws* m_wsi;
  uint8_t* m_audio_buffer;
  size_t m_audio_buffer_max_len;
  size_t m_audio_buffer_write_offset;
  size_t m_audio_buffer_min_freespace;
  struct lws_per_vhost_data* m_vhd;
  notifyHandler_t m_callback;
  log_emit_function m_logger;
  std::string m_username;
  std::string m_password;
  bool m_gracefulShutdown;
  bool m_bidirectional_audio_stream;
};

}  // namespace drachtio

#endif
