#include "xprof_utils.hpp"
#include <cstring>
#include <metababel/metababel.h>
#include <unordered_map>

typedef std::unordered_map<hp_t, bool> region_t;

static void btx_initialize_component(void **usr_data) { *usr_data = new region_t; }

static void btx_finalize_component(void *usr_data) { delete static_cast<region_t *>(usr_data); }

static void region_start_callback(void *btx_handle,
                                  void *usr_data,
                                  int64_t ts,
                                  const char *hostname,
                                  int64_t vpid,
                                  int64_t vtid) {
  (*static_cast<region_t *>(usr_data))[hp_t{hostname, vpid}] = true;
}

static void region_stop_callback(void *btx_handle,
                                 void *usr_data,
                                 int64_t ts,
                                 const char *hostname,
                                 int64_t vpid,
                                 int64_t vtid) {
  (*static_cast<region_t *>(usr_data))[hp_t{hostname, vpid}] = false;
}

static bool is_in_region(const region_t &region, const bt_event *event) {
  const char *name = bt_event_class_get_name(bt_event_borrow_class_const(event));
  if (strncmp(name, "interval:", 9) != 0)
    return true;

  const bt_field *ccf = bt_event_borrow_common_context_field_const(event);
  if (!ccf)
    return true;
  const bt_field *hostname = bt_field_structure_borrow_member_field_by_name_const(ccf, "hostname");
  const bt_field *vpid = bt_field_structure_borrow_member_field_by_name_const(ccf, "vpid");
  if (!hostname || !vpid)
    return true;

  auto it = region.find(
      hp_t{bt_field_string_get_value(hostname), bt_field_integer_signed_get_value(vpid)});
  return it == region.end() || it->second;
}

static void push_downstream(void *btx_handle, void *usr_data, const bt_message *msg) {
  if (bt_message_get_type(msg) == BT_MESSAGE_TYPE_EVENT &&
      !is_in_region(*static_cast<region_t *>(usr_data),
                    bt_message_event_borrow_event_const(msg))) {
    bt_message_put_ref(msg);
    return;
  }
  btx_push_message(btx_handle, msg);
}

void btx_register_usr_callbacks(void *btx_handle) {
  btx_register_callbacks_initialize_component(btx_handle, &btx_initialize_component);
  btx_register_callbacks_lttng_ust_region_start(btx_handle, &region_start_callback);
  btx_register_callbacks_lttng_ust_region_stop(btx_handle, &region_stop_callback);
  btx_register_callbacks_finalize_component(btx_handle, &btx_finalize_component);
  btx_register_on_downstream_message_callback(btx_handle, &push_downstream);
}
