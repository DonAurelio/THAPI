// Stripper: strips events outside the toggle window (param `toggle`), events not in the
// allow list (param `allow`, empty allows every event), and empty streams and packets.

#include "xprof_utils.hpp"
#include <babeltrace2/babeltrace.h>
#include <metababel/metababel.h>
#include <sstream>
#include <string>
#include <unordered_map>
#include <unordered_set>

struct strip_s {
  bool toggle = true;                       // param: gate events by the toggle window
  std::unordered_set<std::string> allow;    // param: empty allows every event name
  std::unordered_map<hp_t, bool> toggle_on; // per (host, vpid); absent: never armed
  std::unordered_map<const bt_stream *, const bt_message *> stream_beginning; // held back
  std::unordered_map<const bt_packet *, const bt_message *> packet_beginning; // held back
};
typedef struct strip_s strip_t;

static void initialize_component_callback(void **usr_data) { *usr_data = new strip_t; }

static void finalize_component_callback(void *usr_data) { delete static_cast<strip_t *>(usr_data); }

static void read_params_callback(void *usr_data, btx_params_t *usr_params) {
  auto *s = static_cast<strip_t *>(usr_data);
  s->toggle = usr_params->toggle;
  std::stringstream ss{usr_params->allow};
  std::string name;
  while (std::getline(ss, name, ','))
    if (!name.empty())
      s->allow.insert(name);
}

static void toggle_start_callback(void *btx_handle,
                                  void *usr_data,
                                  int64_t ts,
                                  const char *hostname,
                                  int64_t vpid,
                                  int64_t vtid) {
  static_cast<strip_t *>(usr_data)->toggle_on[hp_t{hostname, vpid}] = true;
}

static void toggle_stop_callback(void *btx_handle,
                                 void *usr_data,
                                 int64_t ts,
                                 const char *hostname,
                                 int64_t vpid,
                                 int64_t vtid) {
  static_cast<strip_t *>(usr_data)->toggle_on[hp_t{hostname, vpid}] = false;
}

// An event is in the toggle window unless its process is armed and currently off.
// Only events with hostname and vpid in their common context can be attributed; the others are
// forwarded. These are the sampling:* events: thapi_sampling_daemon emits them per node
// (iprof --sample), so they have a hostname but no vpid. tally and timeline need them.
static bool in_toggle(void *usr_data, const bt_event *event) {
  auto *s = static_cast<strip_t *>(usr_data);
  if (!s->toggle)
    return true;

  const bt_field *ccf = bt_event_borrow_common_context_field_const(event);
  const bt_field *hostname =
      ccf ? bt_field_structure_borrow_member_field_by_name_const(ccf, "hostname") : nullptr;
  const bt_field *vpid =
      ccf ? bt_field_structure_borrow_member_field_by_name_const(ccf, "vpid") : nullptr;
  if (!hostname || !vpid)
    return true;

  auto it = s->toggle_on.find(
      hp_t{bt_field_string_get_value(hostname), bt_field_integer_signed_get_value(vpid)});
  return it == s->toggle_on.end() || it->second;
}

static bool is_allowed(void *usr_data, const bt_event *event) {
  auto *s = static_cast<strip_t *>(usr_data);
  const char *name = bt_event_class_get_name(bt_event_borrow_class_const(event));
  return s->allow.empty() || s->allow.count(name);
}

// Forward the held stream/packet beginnings that cover this event.
static void push_beginnings(void *btx_handle, void *usr_data, const bt_event *event) {
  auto *s = static_cast<strip_t *>(usr_data);
  const bt_stream *stream = bt_event_borrow_stream_const(event);

  if (auto it = s->stream_beginning.find(stream); it != s->stream_beginning.end()) {
    btx_push_message(btx_handle, it->second);
    s->stream_beginning.erase(it);
  }
  if (bt_stream_class_supports_packets(bt_stream_borrow_class_const(stream))) {
    if (auto it = s->packet_beginning.find(bt_event_borrow_packet_const(event));
        it != s->packet_beginning.end()) {
      btx_push_message(btx_handle, it->second);
      s->packet_beginning.erase(it);
    }
  }
}

// Forward an end message, unless its beginning is still held: then nothing was
// forwarded for that stream/packet, so drop both.
template <typename T>
static void push_end(void *btx_handle,
                     std::unordered_map<const T *, const bt_message *> &held,
                     const T *key,
                     const bt_message *end) {
  auto it = held.find(key);
  if (it == held.end()) {
    btx_push_message(btx_handle, end);
    return;
  }
  bt_message_put_ref(end);
  bt_message_put_ref(it->second);
  held.erase(it);
}

static void
on_downstream_message_callback(void *btx_handle, void *usr_data, const bt_message *message) {
  auto *s = static_cast<strip_t *>(usr_data);

  switch (bt_message_get_type(message)) {
  case BT_MESSAGE_TYPE_STREAM_BEGINNING:
    s->stream_beginning.insert({bt_message_stream_beginning_borrow_stream_const(message), message});
    break;
  case BT_MESSAGE_TYPE_PACKET_BEGINNING:
    s->packet_beginning.insert({bt_message_packet_beginning_borrow_packet_const(message), message});
    break;
  case BT_MESSAGE_TYPE_EVENT: {
    const bt_event *event = bt_message_event_borrow_event_const(message);
    if (is_allowed(usr_data, event) && in_toggle(usr_data, event)) {
      push_beginnings(btx_handle, usr_data, event);
      btx_push_message(btx_handle, message);
    } else {
      bt_message_put_ref(message);
    }
    break;
  }
  case BT_MESSAGE_TYPE_PACKET_END:
    push_end(btx_handle, s->packet_beginning, bt_message_packet_end_borrow_packet_const(message),
             message);
    break;
  case BT_MESSAGE_TYPE_STREAM_END:
    push_end(btx_handle, s->stream_beginning, bt_message_stream_end_borrow_stream_const(message),
             message);
    break;
  default:
    btx_push_message(btx_handle, message);
  }
}

void btx_register_usr_callbacks(void *btx_handle) {
  btx_register_callbacks_initialize_component(btx_handle, &initialize_component_callback);
  btx_register_callbacks_read_params(btx_handle, &read_params_callback);
  btx_register_callbacks_lttng_ust_toggle_start(btx_handle, &toggle_start_callback);
  btx_register_callbacks_lttng_ust_toggle_stop(btx_handle, &toggle_stop_callback);
  btx_register_callbacks_finalize_component(btx_handle, &finalize_component_callback);
  btx_register_on_downstream_message_callback(btx_handle, &on_downstream_message_callback);
}
