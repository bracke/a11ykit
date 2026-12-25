/*
 * Minimal UI Automation ABI bridge.
 *
 * This file intentionally contains no accessibility semantics. Control type
 * mapping, property mapping, pattern selection, fragment navigation policy,
 * event coalescing, and provider dispatch live in Ada backend-private packages.
 */

#include <stddef.h>
#include <stdint.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#define COBJMACROS
#include <windows.h>
#include <oleauto.h>
#include <uiautomation.h>
#include <stdio.h>
#include <wctype.h>

/* A11YKIT_TRACE: each call UI Automation makes into a provider, on stderr. */
static int a11y_uia_trace_state = -1;
static int a11y_uia_trace_lines = 0;

static int a11y_uia_tracing(void) {
    if (a11y_uia_trace_state < 0) {
        const char *value = getenv("A11YKIT_TRACE");
        a11y_uia_trace_state = value != 0 && value[0] != 0 && value[0] != '0';
    }
    return a11y_uia_trace_state && a11y_uia_trace_lines < 20000;
}

static void a11y_uia_trace(const char *method, uint64_t provider, long arg,
                           HRESULT hr, long long out) {
    ++a11y_uia_trace_lines;
    fprintf(stderr, "uia %lu: %s on %llu (%ld): 0x%08lx -> %lld\n",
            (unsigned long)GetCurrentThreadId(), method,
            (unsigned long long)provider, arg, (unsigned long)hr, out);
    fflush(stderr);
}

static long long a11y_uia_trace_array_length(SAFEARRAY *array) {
    LONG upper = -1;
    if (array == 0) {
        return -1;
    }
    SafeArrayGetUBound(array, 1, &upper);
    return (long long)upper + 1;
}

/* UIAutomationCoreApi.h's marker for a runtime id the host completes; some
   MinGW headers leave it out. */
#ifndef UiaAppendRuntimeId
#define UiaAppendRuntimeId 3
#endif
#endif

typedef int32_t a11y_uia_hresult;
typedef uint32_t (*a11y_uia_callback)(uint64_t session,
                                      uint64_t provider,
                                      uint32_t method,
                                      void *context);
typedef uint32_t (*a11y_uia_frame_callback)(const uint64_t *frame,
                                            void *context);
typedef uint32_t (*a11y_uia_value_callback)(const uint64_t *frame,
                                            uint32_t native_property,
                                            uint32_t *value_kind,
                                            char *utf8_buffer,
                                            uint32_t utf8_capacity,
                                            uint32_t *utf8_used,
                                            void *context);
typedef uint32_t (*a11y_uia_uint32_array_callback)(const uint64_t *frame,
                                                   uint32_t *value_kind,
                                                   uint32_t *items,
                                                   uint32_t capacity,
                                                   uint32_t *used,
                                                   void *context);
typedef uint32_t (*a11y_uia_rectangle_callback)(const uint64_t *frame,
                                                double *left,
                                                double *top,
                                                double *width,
                                                double *height,
                                                void *context);
typedef uint32_t (*a11y_uia_boolean_callback)(const uint64_t *frame,
                                              uint32_t *value,
                                              void *context);
typedef uint32_t (*a11y_uia_pattern_callback)(const uint64_t *frame,
                                              uint32_t native_pattern,
                                              uint32_t *supported,
                                              void *context);
typedef uint32_t (*a11y_uia_state_callback)(const uint64_t *frame,
                                            uint32_t native_state_kind,
                                            uint32_t *state,
                                            void *context);
typedef uint32_t (*a11y_uia_range_value_callback)(const uint64_t *frame,
                                                  double value,
                                                  void *context);
typedef uint32_t (*a11y_uia_range_value_query_callback)(const uint64_t *frame,
                                                        double *numeric_value,
                                                        uint32_t *boolean_value,
                                                        void *context);
typedef uint32_t (*a11y_uia_window_query_callback)(const uint64_t *frame,
                                                   uint32_t *value,
                                                   void *context);

/* Where a fragment's navigation leads: Frame is the asking provider's
   (session, provider, object token), Direction 0 parent, 1 first child,
   2 last child, 3 next sibling, 4 previous sibling. Answers an HRESULT and,
   when there is an element that way, its provider and object token. */
typedef uint32_t (*a11y_uia_navigation_callback)(const uint64_t *frame,
                                                 uint32_t direction,
                                                 uint64_t *target_provider,
                                                 uint64_t *target_object,
                                                 void *context);

/* A node's text, for TextPattern: Frame is the provider's (session,
   provider, object token); its text comes as UTF-8, at most Capacity bytes,
   with the caret plus one (0: none) and the selected run, in UTF-16 code
   units. Answers 1 for a node with text. */
typedef uint32_t (*a11y_uia_text_callback)(const uint64_t *frame,
                                           char *buffer,
                                           uint32_t capacity,
                                           uint32_t *used,
                                           uint32_t *caret,
                                           uint32_t *first,
                                           uint32_t *last,
                                           void *context);
/* A selection a screen reader made in a node's text, in UTF-16 code units;
   an empty one moves the caret. Answers 1 when taken. */
typedef uint32_t (*a11y_uia_select_text_callback)(const uint64_t *frame,
                                                  uint32_t first,
                                                  uint32_t last,
                                                  void *context);

/* The lines a node's text is laid out in: at most Capacity, each its first
   UTF-16 code unit in Starts and its left, top, width and height in Rects,
   in the node's coordinates. Answers how many; 0 is one line, drawn in the
   node's rectangle. */
typedef uint32_t (*a11y_uia_lines_callback)(const uint64_t *frame,
                                            uint32_t *starts,
                                            double *rects,
                                            uint32_t capacity,
                                            void *context);

static a11y_uia_text_callback a11y_uia_text_query_fn = 0;
static a11y_uia_select_text_callback a11y_uia_select_text_fn = 0;
static a11y_uia_lines_callback a11y_uia_lines_fn = 0;

void a11y_uia_set_lines_callback(a11y_uia_lines_callback lines)
{
    a11y_uia_lines_fn = lines;
}

void a11y_uia_set_text_callbacks(a11y_uia_text_callback text,
                                 a11y_uia_select_text_callback select_text)
{
    a11y_uia_text_query_fn = text;
    a11y_uia_select_text_fn = select_text;
}

uint32_t a11y_uia_bridge_is_windows(void)
{
#if defined(_WIN32)
    return 1;
#else
    return 0;
#endif
}

struct a11y_uia_client_runtime_probe {
    uint32_t coinitialized;
    uint32_t automation_created;
    uint32_t root_element_obtained;
    uint32_t root_name_obtained;
    uint32_t client_runtime_available;
    int32_t coinitialize_hresult;
    int32_t cocreate_hresult;
    int32_t get_root_hresult;
    int32_t get_name_hresult;
};

struct a11y_uia_host_window_probe {
    uint32_t window_class_registered;
    uint32_t window_created;
    uint32_t wm_getobject_sent;
    uint32_t uia_root_object_id_matched;
    uint32_t return_raw_element_provider_called;
    uint32_t null_provider_returned_zero;
    uint32_t window_destroyed;
    int32_t register_error;
    int32_t create_error;
    int32_t return_raw_element_provider_lresult;
};

struct a11y_uia_minimal_provider_host_window_probe {
    uint32_t coinitialized;
    uint32_t window_class_registered;
    uint32_t window_created;
    uint32_t provider_created;
    uint32_t wm_getobject_sent;
    uint32_t uia_root_object_id_matched;
    uint32_t return_raw_element_provider_called;
    uint32_t return_raw_element_provider_nonzero;
    uint32_t provider_query_interface_called;
    uint32_t provider_add_ref_called;
    uint32_t provider_release_called;
    uint32_t provider_options_called;
    uint32_t element_from_handle_called;
    uint32_t element_from_handle_succeeded;
    uint32_t window_destroyed;
    uint32_t provider_final_ref_count;
    int32_t coinitialize_hresult;
    int32_t register_error;
    int32_t create_error;
    int32_t return_raw_element_provider_lresult;
    int32_t cocreate_hresult;
    int32_t element_from_handle_hresult;
};

struct a11y_uia_callback_provider_host_window_probe {
    uint32_t coinitialized;
    uint32_t window_class_registered;
    uint32_t window_created;
    uint32_t provider_created;
    uint32_t wm_getobject_sent;
    uint32_t uia_root_object_id_matched;
    uint32_t return_raw_element_provider_called;
    uint32_t return_raw_element_provider_nonzero;
    uint32_t provider_query_interface_called;
    uint32_t provider_add_ref_called;
    uint32_t provider_release_called;
    uint32_t provider_options_called;
    uint32_t provider_options_callback_called;
    uint32_t provider_options_callback_succeeded;
    uint32_t pattern_provider_called;
    uint32_t pattern_provider_callback_called;
    uint32_t pattern_provider_callback_succeeded;
    uint32_t pattern_provider_support_callback_called;
    uint32_t pattern_provider_support_callback_succeeded;
    uint32_t pattern_provider_returned_invoke;
    uint32_t pattern_provider_returned_toggle;
    uint32_t pattern_provider_returned_expand_collapse;
    uint32_t pattern_provider_returned_scroll_item;
    uint32_t pattern_provider_returned_selection_item;
    uint32_t pattern_provider_returned_range_value;
    uint32_t pattern_provider_returned_window;
    uint32_t invoke_provider_invoke_called;
    uint32_t invoke_provider_invoke_callback_called;
    uint32_t invoke_provider_invoke_callback_succeeded;
    uint32_t toggle_provider_toggle_called;
    uint32_t toggle_provider_toggle_callback_called;
    uint32_t toggle_provider_toggle_callback_succeeded;
    uint32_t toggle_provider_get_state_called;
    uint32_t toggle_provider_get_state_callback_called;
    uint32_t toggle_provider_get_state_callback_succeeded;
    uint32_t toggle_provider_state;
    uint32_t expand_collapse_provider_expand_called;
    uint32_t expand_collapse_provider_expand_callback_called;
    uint32_t expand_collapse_provider_expand_callback_succeeded;
    uint32_t expand_collapse_provider_collapse_called;
    uint32_t expand_collapse_provider_collapse_callback_called;
    uint32_t expand_collapse_provider_collapse_callback_succeeded;
    uint32_t expand_collapse_provider_get_state_called;
    uint32_t expand_collapse_provider_get_state_callback_called;
    uint32_t expand_collapse_provider_get_state_callback_succeeded;
    uint32_t expand_collapse_provider_state;
    uint32_t scroll_item_provider_scroll_into_view_called;
    uint32_t scroll_item_provider_scroll_into_view_callback_called;
    uint32_t scroll_item_provider_scroll_into_view_callback_succeeded;
    uint32_t selection_item_provider_select_called;
    uint32_t selection_item_provider_select_callback_called;
    uint32_t selection_item_provider_select_callback_succeeded;
    uint32_t selection_item_provider_add_to_selection_called;
    uint32_t selection_item_provider_add_to_selection_callback_called;
    uint32_t selection_item_provider_add_to_selection_callback_succeeded;
    uint32_t selection_item_provider_remove_from_selection_called;
    uint32_t selection_item_provider_remove_from_selection_callback_called;
    uint32_t selection_item_provider_remove_from_selection_callback_succeeded;
    uint32_t selection_item_provider_get_is_selected_called;
    uint32_t selection_item_provider_get_is_selected_callback_called;
    uint32_t selection_item_provider_get_is_selected_callback_succeeded;
    uint32_t selection_item_provider_is_selected;
    uint32_t selection_item_provider_get_selection_container_called;
    uint32_t selection_item_provider_get_selection_container_callback_called;
    uint32_t selection_item_provider_get_selection_container_callback_succeeded;
    uint32_t selection_item_provider_returned_selection_container;
    uint32_t range_value_provider_set_value_called;
    uint32_t range_value_provider_set_value_callback_called;
    uint32_t range_value_provider_set_value_callback_succeeded;
    uint32_t range_value_provider_get_value_callback_succeeded;
    uint32_t range_value_provider_get_is_read_only_callback_succeeded;
    uint32_t range_value_provider_get_maximum_callback_succeeded;
    uint32_t range_value_provider_get_minimum_callback_succeeded;
    uint32_t range_value_provider_get_large_change_callback_succeeded;
    uint32_t range_value_provider_get_small_change_callback_succeeded;
    uint32_t window_provider_close_called;
    uint32_t window_provider_close_callback_called;
    uint32_t window_provider_close_callback_succeeded;
    uint32_t window_provider_get_can_maximize_callback_succeeded;
    uint32_t window_provider_get_can_minimize_callback_succeeded;
    uint32_t window_provider_get_is_modal_callback_succeeded;
    uint32_t window_provider_get_visual_state_callback_succeeded;
    uint32_t window_provider_get_interaction_state_callback_succeeded;
    uint32_t advise_events_advise_called;
    uint32_t advise_events_advise_callback_called;
    uint32_t advise_events_advise_callback_succeeded;
    uint32_t advise_events_unadvise_called;
    uint32_t advise_events_unadvise_callback_called;
    uint32_t advise_events_unadvise_callback_succeeded;
    uint32_t property_value_called;
    uint32_t property_value_callback_called;
    uint32_t property_value_callback_succeeded;
    uint32_t host_raw_element_provider_called;
    uint32_t host_raw_element_provider_callback_called;
    uint32_t host_raw_element_provider_callback_succeeded;
    uint32_t host_raw_element_provider_returned_host;
    uint32_t fragment_query_interface_called;
    uint32_t fragment_query_interface_succeeded;
    uint32_t fragment_navigate_called;
    uint32_t fragment_navigate_callback_called;
    uint32_t fragment_navigate_callback_succeeded;
    uint32_t fragment_runtime_id_called;
    uint32_t fragment_runtime_id_callback_called;
    uint32_t fragment_runtime_id_callback_succeeded;
    uint32_t fragment_bounding_rectangle_called;
    uint32_t fragment_bounding_rectangle_callback_called;
    uint32_t fragment_bounding_rectangle_callback_succeeded;
    uint32_t fragment_embedded_roots_called;
    uint32_t fragment_embedded_roots_callback_called;
    uint32_t fragment_embedded_roots_callback_succeeded;
    uint32_t fragment_set_focus_called;
    uint32_t fragment_set_focus_callback_called;
    uint32_t fragment_set_focus_callback_succeeded;
    uint32_t fragment_root_called;
    uint32_t fragment_root_callback_called;
    uint32_t fragment_root_callback_succeeded;
    uint32_t fragment_root_query_interface_called;
    uint32_t fragment_root_query_interface_succeeded;
    uint32_t root_from_point_called;
    uint32_t root_from_point_callback_called;
    uint32_t root_from_point_callback_succeeded;
    uint32_t root_from_point_returned_fragment;
    uint32_t root_get_focus_called;
    uint32_t root_get_focus_callback_called;
    uint32_t root_get_focus_callback_succeeded;
    uint32_t root_get_focus_returned_fragment;
    uint32_t full_frame_callback_called;
    uint32_t full_frame_callback_succeeded;
    uint32_t full_frame_simple_count;
    uint32_t full_frame_fragment_count;
    uint32_t full_frame_root_count;
    uint32_t full_frame_advise_events_count;
    uint32_t window_destroyed;
    uint32_t provider_final_ref_count;
    uint64_t options_callback_session;
    uint64_t options_callback_provider;
    uint32_t options_callback_method;
    uint32_t options_callback_hresult;
    uint64_t property_callback_session;
    uint64_t property_callback_provider;
    uint32_t property_callback_method;
    uint32_t property_callback_hresult;
    uint64_t pattern_callback_session;
    uint64_t pattern_callback_provider;
    uint32_t pattern_callback_method;
    uint32_t pattern_callback_hresult;
    uint64_t host_callback_session;
    uint64_t host_callback_provider;
    uint32_t host_callback_method;
    uint32_t host_callback_hresult;
    uint32_t fragment_navigate_callback_method;
    uint32_t fragment_navigate_callback_hresult;
    uint32_t fragment_runtime_id_callback_method;
    uint32_t fragment_runtime_id_callback_hresult;
    uint32_t fragment_bounding_rectangle_callback_method;
    uint32_t fragment_bounding_rectangle_callback_hresult;
    uint32_t fragment_embedded_roots_callback_method;
    uint32_t fragment_embedded_roots_callback_hresult;
    uint32_t fragment_set_focus_callback_method;
    uint32_t fragment_set_focus_callback_hresult;
    uint32_t fragment_root_callback_method;
    uint32_t fragment_root_callback_hresult;
    uint32_t root_from_point_callback_method;
    uint32_t root_from_point_callback_hresult;
    uint32_t root_get_focus_callback_method;
    uint32_t root_get_focus_callback_hresult;
    uint32_t invoke_provider_invoke_callback_method;
    uint32_t invoke_provider_invoke_callback_hresult;
    uint32_t toggle_provider_toggle_callback_method;
    uint32_t toggle_provider_toggle_callback_hresult;
    uint32_t toggle_provider_get_state_callback_hresult;
    uint32_t expand_collapse_provider_expand_callback_method;
    uint32_t expand_collapse_provider_expand_callback_hresult;
    uint32_t expand_collapse_provider_collapse_callback_method;
    uint32_t expand_collapse_provider_collapse_callback_hresult;
    uint32_t expand_collapse_provider_get_state_callback_hresult;
    uint32_t scroll_item_provider_scroll_into_view_callback_method;
    uint32_t scroll_item_provider_scroll_into_view_callback_hresult;
    uint32_t selection_item_provider_select_callback_method;
    uint32_t selection_item_provider_select_callback_hresult;
    uint32_t selection_item_provider_add_to_selection_callback_method;
    uint32_t selection_item_provider_add_to_selection_callback_hresult;
    uint32_t selection_item_provider_remove_from_selection_callback_method;
    uint32_t selection_item_provider_remove_from_selection_callback_hresult;
    uint32_t selection_item_provider_get_is_selected_callback_method;
    uint32_t selection_item_provider_get_is_selected_callback_hresult;
    uint32_t selection_item_provider_get_selection_container_callback_method;
    uint32_t selection_item_provider_get_selection_container_callback_hresult;
    uint32_t range_value_provider_set_value_callback_method;
    uint32_t range_value_provider_set_value_callback_hresult;
    uint32_t range_value_provider_get_value_callback_method;
    uint32_t range_value_provider_get_value_callback_hresult;
    uint32_t range_value_provider_get_is_read_only_callback_method;
    uint32_t range_value_provider_get_is_read_only_callback_hresult;
    uint32_t range_value_provider_get_maximum_callback_method;
    uint32_t range_value_provider_get_maximum_callback_hresult;
    uint32_t range_value_provider_get_minimum_callback_method;
    uint32_t range_value_provider_get_minimum_callback_hresult;
    uint32_t range_value_provider_get_large_change_callback_method;
    uint32_t range_value_provider_get_large_change_callback_hresult;
    uint32_t range_value_provider_get_small_change_callback_method;
    uint32_t range_value_provider_get_small_change_callback_hresult;
    uint32_t window_provider_close_callback_method;
    uint32_t window_provider_close_callback_hresult;
    uint32_t window_provider_get_can_maximize_callback_method;
    uint32_t window_provider_get_can_maximize_callback_hresult;
    uint32_t window_provider_get_can_minimize_callback_method;
    uint32_t window_provider_get_can_minimize_callback_hresult;
    uint32_t window_provider_get_is_modal_callback_method;
    uint32_t window_provider_get_is_modal_callback_hresult;
    uint32_t window_provider_get_visual_state_callback_method;
    uint32_t window_provider_get_visual_state_callback_hresult;
    uint32_t window_provider_get_interaction_state_callback_method;
    uint32_t window_provider_get_interaction_state_callback_hresult;
    uint32_t advise_events_advise_callback_method;
    uint32_t advise_events_advise_callback_hresult;
    uint32_t advise_events_unadvise_callback_method;
    uint32_t advise_events_unadvise_callback_hresult;
    uint64_t full_frame_session;
    uint64_t full_frame_provider;
    uint64_t full_frame_object_token;
    uint64_t full_frame_interface;
    uint64_t full_frame_method;
    uint64_t full_frame_direction;
    uint64_t full_frame_point_x;
    uint64_t full_frame_point_y;
    uint32_t full_frame_hresult;
    int32_t coinitialize_hresult;
    int32_t register_error;
    int32_t create_error;
    int32_t return_raw_element_provider_lresult;
    int32_t provider_options_hresult;
    int32_t property_value_hresult;
    int32_t pattern_provider_hresult;
    int32_t host_raw_element_provider_hresult;
    int32_t fragment_navigate_hresult;
    int32_t fragment_runtime_id_hresult;
    int32_t fragment_bounding_rectangle_hresult;
    int32_t fragment_embedded_roots_hresult;
    int32_t fragment_set_focus_hresult;
    int32_t fragment_root_hresult;
    int32_t root_from_point_hresult;
    int32_t root_get_focus_hresult;
    int32_t invoke_provider_invoke_hresult;
    int32_t toggle_provider_toggle_hresult;
    int32_t toggle_provider_get_state_hresult;
    int32_t expand_collapse_provider_expand_hresult;
    int32_t expand_collapse_provider_collapse_hresult;
    int32_t expand_collapse_provider_get_state_hresult;
    int32_t scroll_item_provider_scroll_into_view_hresult;
    int32_t selection_item_provider_select_hresult;
    int32_t selection_item_provider_add_to_selection_hresult;
    int32_t selection_item_provider_remove_from_selection_hresult;
    int32_t selection_item_provider_get_is_selected_hresult;
    int32_t selection_item_provider_get_selection_container_hresult;
    int32_t range_value_provider_set_value_hresult;
    int32_t range_value_provider_get_value_hresult;
    int32_t range_value_provider_get_is_read_only_hresult;
    int32_t range_value_provider_get_maximum_hresult;
    int32_t range_value_provider_get_minimum_hresult;
    int32_t range_value_provider_get_large_change_hresult;
    int32_t range_value_provider_get_small_change_hresult;
    int32_t window_provider_close_hresult;
    int32_t window_provider_get_can_maximize_hresult;
    int32_t window_provider_get_can_minimize_hresult;
    int32_t window_provider_get_is_modal_hresult;
    int32_t window_provider_get_visual_state_hresult;
    int32_t window_provider_get_interaction_state_hresult;
    int32_t advise_events_advise_hresult;
    int32_t advise_events_unadvise_hresult;
};

#if defined(_WIN32)
static const wchar_t a11y_uia_probe_class_name[] =
    L"A11yKitUiaHostWindowProbe";
static const wchar_t a11y_uia_minimal_provider_probe_class_name[] =
    L"A11yKitUiaMinimalProviderHostWindowProbe";
static const wchar_t a11y_uia_callback_provider_probe_class_name[] =
    L"A11yKitUiaCallbackProviderHostWindowProbe";

struct a11y_uia_minimal_provider {
    const IRawElementProviderSimpleVtbl *lpVtbl;
    volatile LONG refs;
    HWND host_hwnd;
    struct a11y_uia_minimal_provider_host_window_probe *report;
};

struct a11y_uia_minimal_provider_window_context {
    struct a11y_uia_minimal_provider_host_window_probe *report;
    IRawElementProviderSimple *provider;
};

struct a11y_uia_callback_provider {
    const IRawElementProviderSimpleVtbl *lpVtbl;
    struct a11y_uia_callback_provider_fragment_iface *fragment_iface;
    struct a11y_uia_callback_provider_fragment_root_iface *fragment_root_iface;
    struct a11y_uia_callback_provider_invoke_iface *invoke_iface;
    struct a11y_uia_callback_provider_toggle_iface *toggle_iface;
    struct a11y_uia_callback_provider_expand_collapse_iface
        *expand_collapse_iface;
    struct a11y_uia_callback_provider_scroll_item_iface *scroll_item_iface;
    struct a11y_uia_callback_provider_selection_item_iface
        *selection_item_iface;
    struct a11y_uia_callback_provider_range_value_iface *range_value_iface;
    struct a11y_uia_callback_provider_window_iface *window_iface;
    struct a11y_uia_callback_provider_advise_events_iface
        *advise_events_iface;
    volatile LONG refs;
    HWND host_hwnd;
    uint64_t session;
    uint64_t provider;
    uint64_t object_token;
    uint32_t provider_options_method;
    uint32_t pattern_provider_method;
    uint32_t property_value_method;
    uint32_t host_raw_element_provider_method;
    uint32_t fragment_navigate_method;
    uint32_t fragment_runtime_id_method;
    uint32_t fragment_bounding_rectangle_method;
    uint32_t fragment_embedded_roots_method;
    uint32_t fragment_set_focus_method;
    uint32_t fragment_root_method;
    uint32_t root_from_point_method;
    uint32_t root_get_focus_method;
    uint32_t invoke_provider_invoke_method;
    uint32_t toggle_provider_toggle_method;
    uint32_t expand_collapse_provider_expand_method;
    uint32_t expand_collapse_provider_collapse_method;
    uint32_t scroll_item_provider_scroll_into_view_method;
    uint32_t selection_item_provider_select_method;
    uint32_t selection_item_provider_add_to_selection_method;
    uint32_t selection_item_provider_remove_from_selection_method;
    uint32_t selection_item_provider_get_is_selected_method;
    uint32_t selection_item_provider_get_selection_container_method;
    uint32_t range_value_provider_set_value_method;
    uint32_t range_value_provider_get_value_method;
    uint32_t range_value_provider_get_is_read_only_method;
    uint32_t range_value_provider_get_maximum_method;
    uint32_t range_value_provider_get_minimum_method;
    uint32_t range_value_provider_get_large_change_method;
    uint32_t range_value_provider_get_small_change_method;
    uint32_t window_provider_close_method;
    uint32_t window_provider_get_can_maximize_method;
    uint32_t window_provider_get_can_minimize_method;
    uint32_t window_provider_get_is_modal_method;
    uint32_t window_provider_get_visual_state_method;
    uint32_t window_provider_get_interaction_state_method;
    uint32_t advise_events_advise_method;
    uint32_t advise_events_unadvise_method;
    a11y_uia_callback callback;
    a11y_uia_frame_callback frame_callback;
    a11y_uia_value_callback value_callback;
    a11y_uia_uint32_array_callback uint32_array_callback;
    a11y_uia_rectangle_callback rectangle_callback;
    a11y_uia_boolean_callback boolean_callback;
    a11y_uia_pattern_callback pattern_callback;
    a11y_uia_state_callback state_callback;
    a11y_uia_range_value_callback range_value_callback;
    a11y_uia_range_value_query_callback range_value_query_callback;
    a11y_uia_window_query_callback window_query_callback;
    void *callback_context;
    struct a11y_uia_callback_provider_host_window_probe *report;
    a11y_uia_navigation_callback navigation_callback;
    /* The fragment root this element belongs to, held; null on the root. */
    struct a11y_uia_callback_provider *root;
};

struct a11y_uia_callback_provider_fragment_iface {
    const IRawElementProviderFragmentVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_fragment_root_iface {
    const IRawElementProviderFragmentRootVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_invoke_iface {
    const IInvokeProviderVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_toggle_iface {
    const IToggleProviderVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_expand_collapse_iface {
    const IExpandCollapseProviderVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_scroll_item_iface {
    const IScrollItemProviderVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_selection_item_iface {
    const ISelectionItemProviderVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_range_value_iface {
    const IRangeValueProviderVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_window_iface {
    const IWindowProviderVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_advise_events_iface {
    const IRawElementProviderAdviseEventsVtbl *lpVtbl;
    struct a11y_uia_callback_provider *owner;
};

struct a11y_uia_callback_provider_window_context {
    struct a11y_uia_callback_provider_host_window_probe *report;
    IRawElementProviderSimple *provider;
};

#if defined(_WIN32)
#define A11Y_UIA_MAX_WINDOWS 16

struct a11y_uia_live_callback_provider_host {
    HWND hwnd;
    HWND attached_hwnd;
    /* Further application windows, each answering for an element of the
       tree as its own fragment root. */
    HWND window_hwnds[A11Y_UIA_MAX_WINDOWS];
    struct a11y_uia_callback_provider *window_roots[A11Y_UIA_MAX_WINDOWS];
    struct a11y_uia_callback_provider *provider;
    struct a11y_uia_callback_provider_window_context *context;
    uint32_t initialized_here;
    struct a11y_uia_callback_provider_host_window_probe report;
};
#endif

static struct a11y_uia_callback_provider *
a11y_uia_callback_invoke_owner(IInvokeProvider *self);
static struct a11y_uia_callback_provider *
a11y_uia_callback_toggle_owner(IToggleProvider *self);
static struct a11y_uia_callback_provider *
a11y_uia_callback_expand_collapse_owner(IExpandCollapseProvider *self);
static struct a11y_uia_callback_provider *
a11y_uia_callback_scroll_item_owner(IScrollItemProvider *self);
static struct a11y_uia_callback_provider *
a11y_uia_callback_selection_item_owner(ISelectionItemProvider *self);
static struct a11y_uia_callback_provider *
a11y_uia_callback_range_value_owner(IRangeValueProvider *self);
static struct a11y_uia_callback_provider *
a11y_uia_callback_window_owner(IWindowProvider *self);
static struct a11y_uia_callback_provider *
a11y_uia_callback_advise_events_owner(
    IRawElementProviderAdviseEvents *self);

static HRESULT STDMETHODCALLTYPE a11y_uia_minimal_provider_query_interface(
    IRawElementProviderSimple *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_minimal_provider *provider;

    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    provider = (struct a11y_uia_minimal_provider *)self;
    if (provider != 0 && provider->report != 0) {
        provider->report->provider_query_interface_called = 1;
    }

    if (IsEqualIID(iid, &IID_IUnknown) ||
        IsEqualIID(iid, &IID_IRawElementProviderSimple)) {
        *object = self;
        IRawElementProviderSimple_AddRef(self);
        return S_OK;
    }

    return E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_minimal_provider_add_ref(
    IRawElementProviderSimple *self) {
    struct a11y_uia_minimal_provider *provider =
        (struct a11y_uia_minimal_provider *)self;
    LONG refs;

    if (provider == 0) {
        return 0;
    }
    if (provider->report != 0) {
        provider->report->provider_add_ref_called = 1;
    }
    refs = InterlockedIncrement(&provider->refs);
    if (provider->report != 0) {
        provider->report->provider_final_ref_count = (uint32_t)refs;
    }
    return (ULONG)refs;
}

static ULONG STDMETHODCALLTYPE a11y_uia_minimal_provider_release(
    IRawElementProviderSimple *self) {
    struct a11y_uia_minimal_provider *provider =
        (struct a11y_uia_minimal_provider *)self;
    LONG refs;

    if (provider == 0) {
        return 0;
    }
    if (provider->report != 0) {
        provider->report->provider_release_called = 1;
    }
    refs = InterlockedDecrement(&provider->refs);
    if (provider->report != 0) {
        provider->report->provider_final_ref_count = (uint32_t)refs;
    }
    if (refs == 0) {
        free(provider);
    }
    return (ULONG)refs;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_minimal_provider_get_options(
    IRawElementProviderSimple *self,
    enum ProviderOptions *result) {
    struct a11y_uia_minimal_provider *provider =
        (struct a11y_uia_minimal_provider *)self;

    if (provider != 0 && provider->report != 0) {
        provider->report->provider_options_called = 1;
    }
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = ProviderOptions_ServerSideProvider;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_minimal_provider_get_pattern(
    IRawElementProviderSimple *self,
    PATTERNID pattern_id,
    IUnknown **result) {
    (void)self;
    (void)pattern_id;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_minimal_provider_get_property(
    IRawElementProviderSimple *self,
    PROPERTYID property_id,
    VARIANT *result) {
    (void)self;
    (void)property_id;
    if (result == 0) {
        return E_INVALIDARG;
    }
    VariantInit(result);
    result->vt = VT_EMPTY;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_minimal_provider_get_host(
    IRawElementProviderSimple *self,
    IRawElementProviderSimple **result) {
    (void)self;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    return S_OK;
}

static const IRawElementProviderSimpleVtbl a11y_uia_minimal_provider_vtbl = {
    a11y_uia_minimal_provider_query_interface,
    a11y_uia_minimal_provider_add_ref,
    a11y_uia_minimal_provider_release,
    a11y_uia_minimal_provider_get_options,
    a11y_uia_minimal_provider_get_pattern,
    a11y_uia_minimal_provider_get_property,
    a11y_uia_minimal_provider_get_host
};

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_query_interface_impl(
    IRawElementProviderSimple *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider;

    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    provider = (struct a11y_uia_callback_provider *)self;
    if (provider != 0 && provider->report != 0) {
        provider->report->provider_query_interface_called = 1;
    }

    if (IsEqualIID(iid, &IID_IUnknown) ||
        IsEqualIID(iid, &IID_IRawElementProviderSimple)) {
        *object = self;
        IRawElementProviderSimple_AddRef(self);
        return S_OK;
    }

    if (IsEqualIID(iid, &IID_IRawElementProviderFragment)
        && provider != 0 && provider->fragment_iface != 0) {
        *object = provider->fragment_iface;
        if (provider->report != 0) {
            provider->report->fragment_query_interface_called = 1;
            provider->report->fragment_query_interface_succeeded = 1;
        }
        IRawElementProviderSimple_AddRef(self);
        return S_OK;
    }

    if (IsEqualIID(iid, &IID_IRawElementProviderFragmentRoot)
        && provider != 0 && provider->fragment_root_iface != 0) {
        *object = provider->fragment_root_iface;
        if (provider->report != 0) {
            provider->report->fragment_root_query_interface_called = 1;
            provider->report->fragment_root_query_interface_succeeded = 1;
        }
        IRawElementProviderSimple_AddRef(self);
        return S_OK;
    }

    if (IsEqualIID(iid, &IID_IRawElementProviderAdviseEvents)
        && provider != 0 && provider->advise_events_iface != 0) {
        *object = provider->advise_events_iface;
        IRawElementProviderSimple_AddRef(self);
        return S_OK;
    }

    if (IsEqualIID(iid, &IID_IWindowProvider)
        && provider != 0 && provider->window_iface != 0) {
        *object = provider->window_iface;
        IRawElementProviderSimple_AddRef(self);
        return S_OK;
    }

    if (IsEqualIID(iid, &IID_IRangeValueProvider)
        && provider != 0 && provider->range_value_iface != 0) {
        *object = provider->range_value_iface;
        IRawElementProviderSimple_AddRef(self);
        return S_OK;
    }

    return E_NOINTERFACE;
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_query_interface(
    IRawElementProviderSimple *self,
    REFIID iid,
    void **object) {
    HRESULT hr = a11y_uia_callback_provider_query_interface_impl(self, iid, object);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = ((struct a11y_uia_callback_provider *)self);
        a11y_uia_trace("provider_query_interface", owner != 0 ? owner->provider : 0, (long)(iid!=0?(long)iid->Data1:0), hr, (long long)(object!=0&&*object!=0));
    }
    return hr;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_provider_add_ref(
    IRawElementProviderSimple *self) {
    struct a11y_uia_callback_provider *provider =
        (struct a11y_uia_callback_provider *)self;
    LONG refs;

    if (provider == 0) {
        return 0;
    }
    if (provider->report != 0) {
        provider->report->provider_add_ref_called = 1;
    }
    refs = InterlockedIncrement(&provider->refs);
    if (provider->report != 0) {
        provider->report->provider_final_ref_count = (uint32_t)refs;
    }
    return (ULONG)refs;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_provider_release(
    IRawElementProviderSimple *self) {
    struct a11y_uia_callback_provider *provider =
        (struct a11y_uia_callback_provider *)self;
    LONG refs;

    if (provider == 0) {
        return 0;
    }
    if (provider->report != 0) {
        provider->report->provider_release_called = 1;
    }
    refs = InterlockedDecrement(&provider->refs);
    if (provider->report != 0) {
        provider->report->provider_final_ref_count = (uint32_t)refs;
    }
    if (refs == 0) {
        if (provider->root != 0) {
            a11y_uia_callback_provider_release((IRawElementProviderSimple *)provider->root);
        }
        free(provider->fragment_iface);
        free(provider->fragment_root_iface);
        free(provider->invoke_iface);
        free(provider->toggle_iface);
        free(provider->expand_collapse_iface);
        free(provider->scroll_item_iface);
        free(provider->selection_item_iface);
        free(provider->range_value_iface);
        free(provider->window_iface);
        free(provider->advise_events_iface);
        free(provider);
    }
    return (ULONG)refs;
}

static HRESULT a11y_uia_callback_provider_dispatch_with_point(
    struct a11y_uia_callback_provider *provider,
    uint32_t method,
    uint32_t interface_code,
    uint32_t direction_code,
    int64_t point_x,
    int64_t point_y,
    uint32_t *hresult_record,
    uint32_t *called,
    uint32_t *callback_called,
    uint32_t *callback_succeeded) {
    uint32_t callback_result;
    uint64_t frame[8];

    if (called != 0) {
        *called = 1;
    }
    if (provider == 0 || method == 0) {
        return E_FAIL;
    }
    if (callback_called != 0) {
        *callback_called = 1;
    }

    if (provider->frame_callback != 0) {
        frame[0] = provider->session;
        frame[1] = provider->provider;
        frame[2] = provider->object_token;
        frame[3] = interface_code;
        frame[4] = method;
        frame[5] = direction_code;
        frame[6] = (uint64_t)point_x;
        frame[7] = (uint64_t)point_y;
        callback_result =
            provider->frame_callback(frame, provider->callback_context);
        if (provider->report != 0) {
            provider->report->full_frame_callback_called = 1;
            provider->report->full_frame_callback_succeeded =
                (callback_result == 0);
            provider->report->full_frame_session = frame[0];
            provider->report->full_frame_provider = frame[1];
            provider->report->full_frame_object_token = frame[2];
            provider->report->full_frame_interface = frame[3];
            provider->report->full_frame_method = frame[4];
            provider->report->full_frame_direction = frame[5];
            provider->report->full_frame_point_x = frame[6];
            provider->report->full_frame_point_y = frame[7];
            provider->report->full_frame_hresult = callback_result;
            if (interface_code == 2) {
                provider->report->full_frame_simple_count += 1;
            } else if (interface_code == 3) {
                provider->report->full_frame_fragment_count += 1;
            } else if (interface_code == 4) {
                provider->report->full_frame_root_count += 1;
            } else if (interface_code == 5) {
                provider->report->full_frame_advise_events_count += 1;
            }
        }
    } else if (provider->callback != 0) {
        callback_result = provider->callback(provider->session,
                                             provider->provider,
                                             method,
                                             provider->callback_context);
    } else {
        return E_FAIL;
    }

    if (hresult_record != 0) {
        *hresult_record = callback_result;
    }
    if (callback_succeeded != 0) {
        *callback_succeeded = (callback_result == 0);
    }
    return (HRESULT)callback_result;
}

static HRESULT a11y_uia_callback_provider_dispatch(
    struct a11y_uia_callback_provider *provider,
    uint32_t method,
    uint32_t interface_code,
    uint32_t direction_code,
    uint32_t *hresult_record,
    uint32_t *called,
    uint32_t *callback_called,
    uint32_t *callback_succeeded) {
    return a11y_uia_callback_provider_dispatch_with_point(
        provider,
        method,
        interface_code,
        direction_code,
        0,
        0,
        hresult_record,
        called,
        callback_called,
        callback_succeeded);
}

static int a11y_uia_callback_provider_pattern_supported(
    struct a11y_uia_callback_provider *provider,
    PATTERNID pattern_id) {
    uint64_t frame[6];
    uint32_t supported = 0;
    uint32_t callback_result;

    if (provider == 0 || provider->pattern_provider_method == 0) {
        return 0;
    }

    if (provider->pattern_callback == 0) {
        return 1;
    }

    frame[0] = provider->session;
    frame[1] = provider->provider;
    frame[2] = provider->object_token;
    frame[3] = 2;
    frame[4] = provider->pattern_provider_method;
    frame[5] = 0;
    if (provider->report != 0) {
        provider->report->pattern_provider_support_callback_called = 1;
    }
    callback_result =
        provider->pattern_callback(frame,
                                   (uint32_t)pattern_id,
                                   &supported,
                                   provider->callback_context);
    if (provider->report != 0) {
        provider->report->pattern_provider_support_callback_succeeded =
            (callback_result == 0);
    }
    return callback_result == 0 && supported != 0;
}

static HRESULT a11y_uia_callback_provider_state(
    struct a11y_uia_callback_provider *provider,
    uint32_t native_state_kind,
    uint32_t *state,
    uint32_t *hresult_record,
    uint32_t *called,
    uint32_t *callback_called,
    uint32_t *callback_succeeded) {
    uint64_t frame[6];
    uint32_t callback_result;

    if (called != 0) {
        *called = 1;
    }
    if (state == 0) {
        return E_INVALIDARG;
    }
    *state = 0;
    if (provider == 0 || provider->state_callback == 0) {
        return E_FAIL;
    }
    if (callback_called != 0) {
        *callback_called = 1;
    }

    frame[0] = provider->session;
    frame[1] = provider->provider;
    frame[2] = provider->object_token;
    frame[3] = 2;
    frame[4] = provider->property_value_method;
    frame[5] = 0;
    callback_result =
        provider->state_callback(frame,
                                 native_state_kind,
                                 state,
                                 provider->callback_context);
    if (hresult_record != 0) {
        *hresult_record = callback_result;
    }
    if (callback_succeeded != 0) {
        *callback_succeeded = (callback_result == 0);
    }
    return (HRESULT)callback_result;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_get_options_impl(
    IRawElementProviderSimple *self,
    enum ProviderOptions *result) {
    struct a11y_uia_callback_provider *provider =
        (struct a11y_uia_callback_provider *)self;

    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = ProviderOptions_ServerSideProvider;
    if (provider->report != 0) {
        provider->report->options_callback_session = provider->session;
        provider->report->options_callback_provider = provider->provider;
        provider->report->options_callback_method =
            provider->provider_options_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->provider_options_method : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->options_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->provider_options_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->provider_options_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->provider_options_callback_succeeded : 0);
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_get_options(
    IRawElementProviderSimple *self,
    enum ProviderOptions *result) {
    HRESULT hr = a11y_uia_callback_provider_get_options_impl(self, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = ((struct a11y_uia_callback_provider *)self);
        a11y_uia_trace("provider_get_options", owner != 0 ? owner->provider : 0, 0, hr, (long long)(result!=0?(int)*result:-1));
    }
    return hr;
}

static int a11y_uia_text_fetch(struct a11y_uia_callback_provider *provider,
                               WCHAR **text, int *length, int *caret,
                               int *first, int *last);
static HRESULT a11y_uia_text_pattern_create(
    struct a11y_uia_callback_provider *provider, IUnknown **result);

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_get_pattern_impl(
    IRawElementProviderSimple *self,
    PATTERNID pattern_id,
    IUnknown **result) {
    struct a11y_uia_callback_provider *provider =
        (struct a11y_uia_callback_provider *)self;
    HRESULT hr;

    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    /* A node with text is read through TextPattern, from its own text. */
    if (pattern_id == UIA_TextPatternId) {
        if (provider != 0 && a11y_uia_text_fetch(provider, 0, 0, 0, 0, 0)) {
            return a11y_uia_text_pattern_create(provider, result);
        }
        return S_OK;
    }
    if (provider->report != 0) {
        provider->report->pattern_callback_session = provider->session;
        provider->report->pattern_callback_provider = provider->provider;
        provider->report->pattern_callback_method =
            provider->pattern_provider_method;
    }
    hr = a11y_uia_callback_provider_dispatch(
        provider,
        provider->pattern_provider_method,
        2,
        0,
        provider->report != 0 ? &provider->report->pattern_callback_hresult : 0,
        provider->report != 0 ? &provider->report->pattern_provider_called : 0,
        provider->report != 0 ? &provider->report->pattern_provider_callback_called : 0,
        provider->report != 0 ? &provider->report->pattern_provider_callback_succeeded : 0);
    if (SUCCEEDED(hr)
        && a11y_uia_callback_provider_pattern_supported(provider, pattern_id)
        && pattern_id == UIA_InvokePatternId &&
        provider != 0 && provider->invoke_iface != 0) {
        *result = (IUnknown *)provider->invoke_iface;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        if (provider->report != 0) {
            provider->report->pattern_provider_returned_invoke = 1;
        }
    } else if (SUCCEEDED(hr)
               && a11y_uia_callback_provider_pattern_supported(provider,
                                                               pattern_id)
               && pattern_id == UIA_TogglePatternId &&
               provider != 0 && provider->toggle_iface != 0) {
        *result = (IUnknown *)provider->toggle_iface;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        if (provider->report != 0) {
            provider->report->pattern_provider_returned_toggle = 1;
        }
    } else if (SUCCEEDED(hr)
               && a11y_uia_callback_provider_pattern_supported(provider,
                                                               pattern_id)
               && pattern_id == UIA_ExpandCollapsePatternId &&
               provider != 0 && provider->expand_collapse_iface != 0) {
        *result = (IUnknown *)provider->expand_collapse_iface;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        if (provider->report != 0) {
            provider->report->pattern_provider_returned_expand_collapse = 1;
        }
    } else if (SUCCEEDED(hr)
               && a11y_uia_callback_provider_pattern_supported(provider,
                                                               pattern_id)
               && pattern_id == UIA_ScrollItemPatternId &&
               provider != 0 && provider->scroll_item_iface != 0) {
        *result = (IUnknown *)provider->scroll_item_iface;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        if (provider->report != 0) {
            provider->report->pattern_provider_returned_scroll_item = 1;
        }
    } else if (SUCCEEDED(hr)
               && a11y_uia_callback_provider_pattern_supported(provider,
                                                               pattern_id)
               && pattern_id == UIA_SelectionItemPatternId &&
               provider != 0 && provider->selection_item_iface != 0) {
        *result = (IUnknown *)provider->selection_item_iface;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        if (provider->report != 0) {
            provider->report->pattern_provider_returned_selection_item = 1;
        }
    } else if (SUCCEEDED(hr)
               && a11y_uia_callback_provider_pattern_supported(provider,
                                                               pattern_id)
               && pattern_id == UIA_WindowPatternId &&
               provider != 0 && provider->window_iface != 0) {
        *result = (IUnknown *)provider->window_iface;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        if (provider->report != 0) {
            provider->report->pattern_provider_returned_window = 1;
        }
    } else if (SUCCEEDED(hr)
               && a11y_uia_callback_provider_pattern_supported(provider,
                                                               pattern_id)
               && pattern_id == UIA_RangeValuePatternId &&
               provider != 0 && provider->range_value_iface != 0) {
        *result = (IUnknown *)provider->range_value_iface;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        if (provider->report != 0) {
            provider->report->pattern_provider_returned_range_value = 1;
        }
    }
    return hr;
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_get_pattern(
    IRawElementProviderSimple *self,
    PATTERNID pattern_id,
    IUnknown **result) {
    HRESULT hr = a11y_uia_callback_provider_get_pattern_impl(self, pattern_id, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = ((struct a11y_uia_callback_provider *)self);
        a11y_uia_trace("provider_get_pattern", owner != 0 ? owner->provider : 0, (long)pattern_id, hr, (long long)(result!=0&&*result!=0));
    }
    return hr;
}

/* The tree's rectangles are in the window's client area; UI Automation's are
   on the screen. Move one by where the window hosting the element's
   fragment shows its client area. */
static void a11y_uia_client_to_screen(struct a11y_uia_callback_provider *provider,
                                      double *left, double *top) {
    struct a11y_uia_callback_provider *root;
    POINT origin;
    if (provider == 0) {
        return;
    }
    root = provider->root != 0 ? provider->root : provider;
    if (root->host_hwnd == 0) {
        return;
    }
    origin.x = 0;
    origin.y = 0;
    if (ClientToScreen(root->host_hwnd, &origin)) {
        *left += (double)origin.x;
        *top += (double)origin.y;
    }
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_get_property_impl(
    IRawElementProviderSimple *self,
    PROPERTYID property_id,
    VARIANT *result) {
    struct a11y_uia_callback_provider *provider =
        (struct a11y_uia_callback_provider *)self;
    HRESULT hr;
    uint64_t frame[6];
    uint32_t value_kind = 0;
    uint32_t utf8_used = 0;
    char utf8_buffer[4096];

    if (result == 0) {
        return E_INVALIDARG;
    }
    VariantInit(result);
    result->vt = VT_EMPTY;
    if (provider->report != 0) {
        provider->report->property_callback_session = provider->session;
        provider->report->property_callback_provider = provider->provider;
        provider->report->property_callback_method =
            provider->property_value_method;
    }
    hr = a11y_uia_callback_provider_dispatch(
        provider,
        provider->property_value_method,
        2,
        0,
        provider->report != 0 ? &provider->report->property_callback_hresult : 0,
        provider->report != 0 ? &provider->report->property_value_called : 0,
        provider->report != 0 ? &provider->report->property_value_callback_called : 0,
        provider->report != 0 ? &provider->report->property_value_callback_succeeded : 0);
    if (SUCCEEDED(hr) && provider != 0 &&
        property_id == UIA_BoundingRectanglePropertyId &&
        provider->rectangle_callback != 0) {
        double left = 0.0;
        double top = 0.0;
        double width = 0.0;
        double height = 0.0;
        SAFEARRAY *array_value = 0;
        double *items = 0;
        frame[0] = provider->session;
        frame[1] = provider->provider;
        frame[2] = provider->object_token;
        /* A fragment method, asked as the fragment interface: as the simple
           one it is refused and the property comes back empty. */
        frame[3] = 3;
        frame[4] = provider->fragment_bounding_rectangle_method;
        frame[5] = 0;
        hr = (HRESULT)provider->rectangle_callback(
            frame, &left, &top, &width, &height, provider->callback_context);
        if (FAILED(hr)) {
            return hr;
        }
        a11y_uia_client_to_screen(provider, &left, &top);
        array_value = SafeArrayCreateVector(VT_R8, 0, 4);
        if (array_value == 0) {
            return E_OUTOFMEMORY;
        }
        hr = SafeArrayAccessData(array_value, (void **)&items);
        if (FAILED(hr)) {
            SafeArrayDestroy(array_value);
            return hr;
        }
        items[0] = left;
        items[1] = top;
        items[2] = width;
        items[3] = height;
        hr = SafeArrayUnaccessData(array_value);
        if (FAILED(hr)) {
            SafeArrayDestroy(array_value);
            return hr;
        }
        result->vt = VT_ARRAY | VT_R8;
        result->parray = array_value;
        return S_OK;
    }
    if (SUCCEEDED(hr) && provider != 0 && provider->value_callback != 0) {
        memset(utf8_buffer, 0, sizeof(utf8_buffer));
        frame[0] = provider->session;
        frame[1] = provider->provider;
        frame[2] = provider->object_token;
        frame[3] = 2;
        frame[4] = provider->property_value_method;
        frame[5] = 0;
        hr = (HRESULT)provider->value_callback(
            frame,
            (uint32_t)property_id,
            &value_kind,
            utf8_buffer,
            (uint32_t)sizeof(utf8_buffer),
            &utf8_used,
            provider->callback_context);
        /* Only a string's count is a length in the buffer; an integer
           answer (a control type is 50000 and up) travels in the same
           field. */
        if (SUCCEEDED(hr) && value_kind == 1 && utf8_used > sizeof(utf8_buffer)) {
            return E_FAIL;
        }
        if (SUCCEEDED(hr) && value_kind == 1) {
            if (utf8_used > (uint32_t)INT_MAX) {
                return E_FAIL;
            }
            int wide_units = MultiByteToWideChar(
                CP_UTF8, MB_ERR_INVALID_CHARS, utf8_buffer,
                (int)utf8_used, 0, 0);
            if (utf8_used != 0 && wide_units == 0) {
                return E_FAIL;
            }
            result->vt = VT_BSTR;
            result->bstrVal = SysAllocStringLen(0, (UINT)wide_units);
            if (result->bstrVal == 0 && wide_units != 0) {
                result->vt = VT_EMPTY;
                return E_OUTOFMEMORY;
            }
            if (wide_units != 0) {
                if (MultiByteToWideChar(
                        CP_UTF8, MB_ERR_INVALID_CHARS, utf8_buffer,
                        (int)utf8_used, result->bstrVal, wide_units) !=
                    wide_units) {
                    SysFreeString(result->bstrVal);
                    result->bstrVal = 0;
                    result->vt = VT_EMPTY;
                    return E_FAIL;
                }
            }
        } else if (SUCCEEDED(hr) && value_kind == 3) {
            result->vt = VT_I4;
            result->lVal = (LONG)utf8_used;
        } else if (SUCCEEDED(hr) && value_kind == 4) {
            result->vt = VT_BOOL;
            result->boolVal = utf8_used != 0 ? VARIANT_TRUE : VARIANT_FALSE;
        } else if (SUCCEEDED(hr) && value_kind == 5) {
            result->vt = VT_EMPTY;
        } else if (SUCCEEDED(hr) && value_kind == 6) {
            result->vt = VT_EMPTY;
        }
    }
    return hr;
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_get_property(
    IRawElementProviderSimple *self,
    PROPERTYID property_id,
    VARIANT *result) {
    HRESULT hr = a11y_uia_callback_provider_get_property_impl(self, property_id, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = ((struct a11y_uia_callback_provider *)self);
        a11y_uia_trace("provider_get_property", owner != 0 ? owner->provider : 0, (long)property_id, hr, (long long)(result!=0?result->vt:-1));
    }
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_get_host_impl(
    IRawElementProviderSimple *self,
    IRawElementProviderSimple **result) {
    struct a11y_uia_callback_provider *provider =
        (struct a11y_uia_callback_provider *)self;
    uint32_t callback_result;

    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (provider->report != 0) {
        provider->report->host_callback_session = provider->session;
        provider->report->host_callback_provider = provider->provider;
        provider->report->host_callback_method =
            provider->host_raw_element_provider_method;
    }
    callback_result = (uint32_t)a11y_uia_callback_provider_dispatch(
        provider,
        provider->host_raw_element_provider_method,
        2,
        0,
        provider->report != 0 ? &provider->report->host_callback_hresult : 0,
        provider->report != 0 ? &provider->report->host_raw_element_provider_called : 0,
        provider->report != 0 ? &provider->report->host_raw_element_provider_callback_called : 0,
        provider->report != 0 ? &provider->report->host_raw_element_provider_callback_succeeded : 0);
    if (SUCCEEDED((HRESULT)callback_result) && provider->host_hwnd != 0) {
        HRESULT host_hr = UiaHostProviderFromHwnd(provider->host_hwnd, result);
        if (SUCCEEDED(host_hr) && result != 0 && *result != 0 &&
            provider->report != 0) {
            provider->report->host_raw_element_provider_returned_host = 1;
        }
        return host_hr;
    }
    return (HRESULT)callback_result;
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_provider_get_host(
    IRawElementProviderSimple *self,
    IRawElementProviderSimple **result) {
    HRESULT hr = a11y_uia_callback_provider_get_host_impl(self, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = ((struct a11y_uia_callback_provider *)self);
        a11y_uia_trace("provider_get_host", owner != 0 ? owner->provider : 0, 0, hr, (long long)(result!=0&&*result!=0));
    }
    return hr;
}

static const IRawElementProviderSimpleVtbl a11y_uia_callback_provider_vtbl = {
    a11y_uia_callback_provider_query_interface,
    a11y_uia_callback_provider_add_ref,
    a11y_uia_callback_provider_release,
    a11y_uia_callback_provider_get_options,
    a11y_uia_callback_provider_get_pattern,
    a11y_uia_callback_provider_get_property,
    a11y_uia_callback_provider_get_host
};

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_invoke_query_interface(
    IInvokeProvider *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_invoke_owner(self);
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (provider == 0) {
        return E_FAIL;
    }
    if (IsEqualIID(iid, &IID_IUnknown)) {
        *object = (IRawElementProviderSimple *)provider;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    if (IsEqualIID(iid, &IID_IInvokeProvider)) {
        *object = self;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    /* COM identity: every interface reaches the object's others. */
    return provider != 0
        ? a11y_uia_callback_provider_query_interface(
              (IRawElementProviderSimple *)provider, iid, object)
        : E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_invoke_add_ref(
    IInvokeProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_invoke_owner(self);
    return a11y_uia_callback_provider_add_ref
      ((IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_invoke_release(
    IInvokeProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_invoke_owner(self);
    return a11y_uia_callback_provider_release
      ((IRawElementProviderSimple *)provider);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_invoke_invoke(
    IInvokeProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_invoke_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report->invoke_provider_invoke_callback_method =
            provider->invoke_provider_invoke_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->invoke_provider_invoke_method : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->invoke_provider_invoke_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->invoke_provider_invoke_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->invoke_provider_invoke_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->invoke_provider_invoke_callback_succeeded : 0);
}

static const IInvokeProviderVtbl a11y_uia_callback_invoke_vtbl = {
    a11y_uia_callback_invoke_query_interface,
    a11y_uia_callback_invoke_add_ref,
    a11y_uia_callback_invoke_release,
    a11y_uia_callback_invoke_invoke
};

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_toggle_query_interface(
    IToggleProvider *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_toggle_owner(self);
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (provider == 0) {
        return E_FAIL;
    }
    if (IsEqualIID(iid, &IID_IUnknown)) {
        *object = (IRawElementProviderSimple *)provider;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    if (IsEqualIID(iid, &IID_IToggleProvider)) {
        *object = self;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    /* COM identity: every interface reaches the object's others. */
    return provider != 0
        ? a11y_uia_callback_provider_query_interface(
              (IRawElementProviderSimple *)provider, iid, object)
        : E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_toggle_add_ref(
    IToggleProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_toggle_owner(self);
    return a11y_uia_callback_provider_add_ref
      ((IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_toggle_release(
    IToggleProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_toggle_owner(self);
    return a11y_uia_callback_provider_release
      ((IRawElementProviderSimple *)provider);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_toggle_toggle(
    IToggleProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_toggle_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report->toggle_provider_toggle_callback_method =
            provider->toggle_provider_toggle_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->toggle_provider_toggle_method : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->toggle_provider_toggle_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->toggle_provider_toggle_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->toggle_provider_toggle_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->toggle_provider_toggle_callback_succeeded : 0);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_toggle_get_state(
    IToggleProvider *self,
    enum ToggleState *state) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_toggle_owner(self);
    uint32_t semantic_state = 0;
    HRESULT hr;

    if (state == 0) {
        return E_INVALIDARG;
    }
    *state = ToggleState_Off;
    hr = a11y_uia_callback_provider_state(
        provider,
        1,
        &semantic_state,
        provider != 0 && provider->report != 0
            ? &provider->report->toggle_provider_get_state_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->toggle_provider_get_state_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->toggle_provider_get_state_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->toggle_provider_get_state_callback_succeeded
            : 0);
    if (SUCCEEDED(hr)) {
        if (semantic_state == 2) {
            *state = ToggleState_Indeterminate;
        } else if (semantic_state == 1) {
            *state = ToggleState_On;
        } else {
            *state = ToggleState_Off;
        }
        if (provider != 0 && provider->report != 0) {
            provider->report->toggle_provider_state = semantic_state;
        }
    }
    return hr;
}

static const IToggleProviderVtbl a11y_uia_callback_toggle_vtbl = {
    a11y_uia_callback_toggle_query_interface,
    a11y_uia_callback_toggle_add_ref,
    a11y_uia_callback_toggle_release,
    a11y_uia_callback_toggle_toggle,
    a11y_uia_callback_toggle_get_state
};

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_expand_collapse_query_interface(
    IExpandCollapseProvider *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_expand_collapse_owner(self);
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (provider == 0) {
        return E_FAIL;
    }
    if (IsEqualIID(iid, &IID_IUnknown)) {
        *object = (IRawElementProviderSimple *)provider;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    if (IsEqualIID(iid, &IID_IExpandCollapseProvider)) {
        *object = self;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    /* COM identity: every interface reaches the object's others. */
    return provider != 0
        ? a11y_uia_callback_provider_query_interface(
              (IRawElementProviderSimple *)provider, iid, object)
        : E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_expand_collapse_add_ref(
    IExpandCollapseProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_expand_collapse_owner(self);
    return a11y_uia_callback_provider_add_ref
      ((IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_expand_collapse_release(
    IExpandCollapseProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_expand_collapse_owner(self);
    return a11y_uia_callback_provider_release
      ((IRawElementProviderSimple *)provider);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_expand_collapse_expand(
    IExpandCollapseProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_expand_collapse_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report->expand_collapse_provider_expand_callback_method =
            provider->expand_collapse_provider_expand_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->expand_collapse_provider_expand_method : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->expand_collapse_provider_expand_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->expand_collapse_provider_expand_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->expand_collapse_provider_expand_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->expand_collapse_provider_expand_callback_succeeded
            : 0);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_expand_collapse_collapse(
    IExpandCollapseProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_expand_collapse_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report->expand_collapse_provider_collapse_callback_method =
            provider->expand_collapse_provider_collapse_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->expand_collapse_provider_collapse_method : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->expand_collapse_provider_collapse_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->expand_collapse_provider_collapse_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->expand_collapse_provider_collapse_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->expand_collapse_provider_collapse_callback_succeeded
            : 0);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_expand_collapse_get_state(
    IExpandCollapseProvider *self,
    enum ExpandCollapseState *state) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_expand_collapse_owner(self);
    uint32_t semantic_state = 0;
    HRESULT hr;

    if (state == 0) {
        return E_INVALIDARG;
    }
    *state = ExpandCollapseState_Collapsed;
    hr = a11y_uia_callback_provider_state(
        provider,
        2,
        &semantic_state,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->expand_collapse_provider_get_state_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->expand_collapse_provider_get_state_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->expand_collapse_provider_get_state_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->expand_collapse_provider_get_state_callback_succeeded
            : 0);
    if (SUCCEEDED(hr)) {
        *state = semantic_state != 0
            ? ExpandCollapseState_Expanded
            : ExpandCollapseState_Collapsed;
        if (provider != 0 && provider->report != 0) {
            provider->report->expand_collapse_provider_state =
                semantic_state;
        }
    }
    return hr;
}

static const IExpandCollapseProviderVtbl
a11y_uia_callback_expand_collapse_vtbl = {
    a11y_uia_callback_expand_collapse_query_interface,
    a11y_uia_callback_expand_collapse_add_ref,
    a11y_uia_callback_expand_collapse_release,
    a11y_uia_callback_expand_collapse_expand,
    a11y_uia_callback_expand_collapse_collapse,
    a11y_uia_callback_expand_collapse_get_state
};

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_scroll_item_query_interface(
    IScrollItemProvider *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_scroll_item_owner(self);
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (provider == 0) {
        return E_FAIL;
    }
    if (IsEqualIID(iid, &IID_IUnknown)) {
        *object = (IRawElementProviderSimple *)provider;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    if (IsEqualIID(iid, &IID_IScrollItemProvider)) {
        *object = self;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    /* COM identity: every interface reaches the object's others. */
    return provider != 0
        ? a11y_uia_callback_provider_query_interface(
              (IRawElementProviderSimple *)provider, iid, object)
        : E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_scroll_item_add_ref(
    IScrollItemProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_scroll_item_owner(self);
    return a11y_uia_callback_provider_add_ref
      ((IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_scroll_item_release(
    IScrollItemProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_scroll_item_owner(self);
    return a11y_uia_callback_provider_release
      ((IRawElementProviderSimple *)provider);
}

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_scroll_item_scroll_into_view(
    IScrollItemProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_scroll_item_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report->scroll_item_provider_scroll_into_view_callback_method =
            provider->scroll_item_provider_scroll_into_view_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0
            ? provider->scroll_item_provider_scroll_into_view_method
            : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->scroll_item_provider_scroll_into_view_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->scroll_item_provider_scroll_into_view_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->scroll_item_provider_scroll_into_view_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->scroll_item_provider_scroll_into_view_callback_succeeded
            : 0);
}

static const IScrollItemProviderVtbl a11y_uia_callback_scroll_item_vtbl = {
    a11y_uia_callback_scroll_item_query_interface,
    a11y_uia_callback_scroll_item_add_ref,
    a11y_uia_callback_scroll_item_release,
    a11y_uia_callback_scroll_item_scroll_into_view
};

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_selection_item_query_interface(
    ISelectionItemProvider *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_selection_item_owner(self);
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (provider == 0) {
        return E_FAIL;
    }
    if (IsEqualIID(iid, &IID_IUnknown)) {
        *object = (IRawElementProviderSimple *)provider;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    if (IsEqualIID(iid, &IID_ISelectionItemProvider)) {
        *object = self;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    /* COM identity: every interface reaches the object's others. */
    return provider != 0
        ? a11y_uia_callback_provider_query_interface(
              (IRawElementProviderSimple *)provider, iid, object)
        : E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_selection_item_add_ref(
    ISelectionItemProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_selection_item_owner(self);
    return a11y_uia_callback_provider_add_ref
      ((IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_selection_item_release(
    ISelectionItemProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_selection_item_owner(self);
    return a11y_uia_callback_provider_release
      ((IRawElementProviderSimple *)provider);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_selection_item_select(
    ISelectionItemProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_selection_item_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report->selection_item_provider_select_callback_method =
            provider->selection_item_provider_select_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->selection_item_provider_select_method : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_select_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->selection_item_provider_select_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_select_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_select_callback_succeeded
            : 0);
}

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_selection_item_add_to_selection(
    ISelectionItemProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_selection_item_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report
            ->selection_item_provider_add_to_selection_callback_method =
            provider->selection_item_provider_add_to_selection_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0
            ? provider->selection_item_provider_add_to_selection_method
            : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_add_to_selection_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_add_to_selection_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_add_to_selection_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_add_to_selection_callback_succeeded
            : 0);
}

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_selection_item_remove_from_selection(
    ISelectionItemProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_selection_item_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report
            ->selection_item_provider_remove_from_selection_callback_method =
            provider->selection_item_provider_remove_from_selection_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0
            ? provider->selection_item_provider_remove_from_selection_method
            : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_remove_from_selection_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_remove_from_selection_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_remove_from_selection_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_remove_from_selection_callback_succeeded
            : 0);
}

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_selection_item_get_is_selected(
    ISelectionItemProvider *self,
    BOOL *selected) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_selection_item_owner(self);
    uint64_t frame[6];
    uint32_t value = 0;
    uint32_t callback_result;

    if (selected == 0) {
        return E_INVALIDARG;
    }
    *selected = FALSE;
    if (provider == 0 ||
        provider->selection_item_provider_get_is_selected_method == 0) {
        return E_FAIL;
    }
    if (provider->report != 0) {
        provider->report->selection_item_provider_get_is_selected_called = 1;
        provider->report
            ->selection_item_provider_get_is_selected_callback_method =
            provider->selection_item_provider_get_is_selected_method;
    }
    if (provider->boolean_callback == 0) {
        return E_FAIL;
    }

    frame[0] = provider->session;
    frame[1] = provider->provider;
    frame[2] = provider->object_token;
    frame[3] = 2;
    frame[4] = provider->selection_item_provider_get_is_selected_method;
    frame[5] = 0;
    if (provider->report != 0) {
        provider->report
            ->selection_item_provider_get_is_selected_callback_called = 1;
    }
    callback_result =
        provider->boolean_callback(frame, &value, provider->callback_context);
    if (provider->report != 0) {
        provider->report
            ->selection_item_provider_get_is_selected_callback_hresult =
            callback_result;
        provider->report
            ->selection_item_provider_get_is_selected_callback_succeeded =
            (callback_result == 0);
        provider->report->selection_item_provider_is_selected =
            (value != 0);
    }
    if (callback_result != 0) {
        return (HRESULT)callback_result;
    }
    *selected = value != 0 ? TRUE : FALSE;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_selection_item_get_selection_container(
    ISelectionItemProvider *self,
    IRawElementProviderSimple **container) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_selection_item_owner(self);
    HRESULT hr;

    if (container == 0) {
        return E_INVALIDARG;
    }
    *container = 0;
    if (provider != 0 && provider->report != 0) {
        provider->report
            ->selection_item_provider_get_selection_container_callback_method =
            provider->selection_item_provider_get_selection_container_method;
    }
    hr = a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0
            ? provider->selection_item_provider_get_selection_container_method
            : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_get_selection_container_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_get_selection_container_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_get_selection_container_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report
                   ->selection_item_provider_get_selection_container_callback_succeeded
            : 0);
    if (SUCCEEDED(hr) && provider != 0) {
        *container = (IRawElementProviderSimple *)provider;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        if (provider->report != 0) {
            provider->report
                ->selection_item_provider_returned_selection_container = 1;
        }
    }
    return hr;
}

static const ISelectionItemProviderVtbl
a11y_uia_callback_selection_item_vtbl = {
    a11y_uia_callback_selection_item_query_interface,
    a11y_uia_callback_selection_item_add_ref,
    a11y_uia_callback_selection_item_release,
    a11y_uia_callback_selection_item_select,
    a11y_uia_callback_selection_item_add_to_selection,
    a11y_uia_callback_selection_item_remove_from_selection,
    a11y_uia_callback_selection_item_get_is_selected,
    a11y_uia_callback_selection_item_get_selection_container
};

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_range_value_query_interface(
    IRangeValueProvider *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (provider == 0) {
        return E_FAIL;
    }
    if (IsEqualIID(iid, &IID_IUnknown)) {
        *object = (IRawElementProviderSimple *)provider;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    if (IsEqualIID(iid, &IID_IRangeValueProvider)) {
        *object = self;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    /* COM identity: every interface reaches the object's others. */
    return provider != 0
        ? a11y_uia_callback_provider_query_interface(
              (IRawElementProviderSimple *)provider, iid, object)
        : E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_range_value_add_ref(
    IRangeValueProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    return a11y_uia_callback_provider_add_ref
      ((IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_range_value_release(
    IRangeValueProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    return a11y_uia_callback_provider_release
      ((IRawElementProviderSimple *)provider);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_range_value_set_value(
    IRangeValueProvider *self,
    double value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    uint64_t frame[6];
    uint32_t callback_result;

    if (provider != 0 && provider->report != 0) {
        provider->report->range_value_provider_set_value_called = 1;
        provider->report->range_value_provider_set_value_callback_method =
            provider->range_value_provider_set_value_method;
    }
    if (provider == 0 || provider->range_value_provider_set_value_method == 0
        || provider->range_value_callback == 0) {
        return E_FAIL;
    }

    if (provider->report != 0) {
        provider->report->range_value_provider_set_value_callback_called = 1;
    }
    frame[0] = provider->session;
    frame[1] = provider->provider;
    frame[2] = provider->object_token;
    frame[3] = 2;
    frame[4] = provider->range_value_provider_set_value_method;
    frame[5] = 0;
    callback_result =
        provider->range_value_callback(frame,
                                       value,
                                       provider->callback_context);
    if (provider->report != 0) {
        provider->report->range_value_provider_set_value_callback_hresult =
            callback_result;
        provider->report->range_value_provider_set_value_callback_succeeded =
            (callback_result == 0);
        provider->report->full_frame_callback_called = 1;
        provider->report->full_frame_callback_succeeded =
            (callback_result == 0);
        provider->report->full_frame_simple_count += 1;
        provider->report->full_frame_session = frame[0];
        provider->report->full_frame_provider = frame[1];
        provider->report->full_frame_object_token = frame[2];
        provider->report->full_frame_interface = frame[3];
        provider->report->full_frame_method = frame[4];
        provider->report->full_frame_direction = frame[5];
        provider->report->full_frame_point_x = 0;
        provider->report->full_frame_point_y = 0;
        provider->report->full_frame_hresult = callback_result;
    }
    return (HRESULT)callback_result;
}

static HRESULT a11y_uia_callback_range_value_query(
    struct a11y_uia_callback_provider *provider,
    uint32_t method,
    double *numeric_value,
    BOOL *boolean_value,
    uint32_t *report_method,
    uint32_t *report_hresult,
    uint32_t *report_succeeded) {
    uint64_t frame[6];
    uint32_t boolean_result = 0;
    uint32_t callback_result;

    if (numeric_value != 0) {
        *numeric_value = 0.0;
    }
    if (boolean_value != 0) {
        *boolean_value = FALSE;
    }
    if (report_method != 0) {
        *report_method = method;
    }
    if (provider == 0 || method == 0
        || provider->range_value_query_callback == 0
        || numeric_value == 0 || boolean_value == 0) {
        return E_FAIL;
    }

    frame[0] = provider->session;
    frame[1] = provider->provider;
    frame[2] = provider->object_token;
    frame[3] = 2;
    frame[4] = method;
    frame[5] = 0;
    callback_result =
        provider->range_value_query_callback(frame,
                                            numeric_value,
                                            &boolean_result,
                                            provider->callback_context);
    *boolean_value = boolean_result != 0 ? TRUE : FALSE;
    if (report_hresult != 0) {
        *report_hresult = callback_result;
    }
    if (report_succeeded != 0) {
        *report_succeeded = (callback_result == 0);
    }
    if (provider->report != 0) {
        provider->report->full_frame_callback_called = 1;
        provider->report->full_frame_callback_succeeded =
            (callback_result == 0);
        provider->report->full_frame_simple_count += 1;
        provider->report->full_frame_session = frame[0];
        provider->report->full_frame_provider = frame[1];
        provider->report->full_frame_object_token = frame[2];
        provider->report->full_frame_interface = frame[3];
        provider->report->full_frame_method = frame[4];
        provider->report->full_frame_direction = frame[5];
        provider->report->full_frame_point_x = 0;
        provider->report->full_frame_point_y = 0;
        provider->report->full_frame_hresult = callback_result;
    }
    return (HRESULT)callback_result;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_range_value_get_value(
    IRangeValueProvider *self,
    double *value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    BOOL ignored = FALSE;
    if (value == 0) {
        return E_INVALIDARG;
    }
    return a11y_uia_callback_range_value_query
      (provider,
       provider != 0 ? provider->range_value_provider_get_value_method : 0,
       value,
       &ignored,
       provider != 0 && provider->report != 0
          ? &provider->report->range_value_provider_get_value_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report->range_value_provider_get_value_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report->range_value_provider_get_value_callback_succeeded
          : 0);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_range_value_get_read_only(
    IRangeValueProvider *self,
    BOOL *value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    double ignored = 0.0;
    if (value == 0) {
        return E_INVALIDARG;
    }
    return a11y_uia_callback_range_value_query
      (provider,
       provider != 0
          ? provider->range_value_provider_get_is_read_only_method : 0,
       &ignored,
       value,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_is_read_only_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_is_read_only_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_is_read_only_callback_succeeded
          : 0);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_range_value_get_maximum(
    IRangeValueProvider *self,
    double *value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    BOOL ignored = FALSE;
    if (value == 0) {
        return E_INVALIDARG;
    }
    return a11y_uia_callback_range_value_query
      (provider,
       provider != 0 ? provider->range_value_provider_get_maximum_method : 0,
       value,
       &ignored,
       provider != 0 && provider->report != 0
          ? &provider->report->range_value_provider_get_maximum_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report->range_value_provider_get_maximum_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_maximum_callback_succeeded
          : 0);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_range_value_get_minimum(
    IRangeValueProvider *self,
    double *value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    BOOL ignored = FALSE;
    if (value == 0) {
        return E_INVALIDARG;
    }
    return a11y_uia_callback_range_value_query
      (provider,
       provider != 0 ? provider->range_value_provider_get_minimum_method : 0,
       value,
       &ignored,
       provider != 0 && provider->report != 0
          ? &provider->report->range_value_provider_get_minimum_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report->range_value_provider_get_minimum_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_minimum_callback_succeeded
          : 0);
}

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_range_value_get_large_change(
    IRangeValueProvider *self,
    double *value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    BOOL ignored = FALSE;
    if (value == 0) {
        return E_INVALIDARG;
    }
    return a11y_uia_callback_range_value_query
      (provider,
       provider != 0
          ? provider->range_value_provider_get_large_change_method : 0,
       value,
       &ignored,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_large_change_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_large_change_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_large_change_callback_succeeded
          : 0);
}

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_range_value_get_small_change(
    IRangeValueProvider *self,
    double *value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_range_value_owner(self);
    BOOL ignored = FALSE;
    if (value == 0) {
        return E_INVALIDARG;
    }
    return a11y_uia_callback_range_value_query
      (provider,
       provider != 0
          ? provider->range_value_provider_get_small_change_method : 0,
       value,
       &ignored,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_small_change_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_small_change_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->range_value_provider_get_small_change_callback_succeeded
          : 0);
}

static const IRangeValueProviderVtbl
a11y_uia_callback_range_value_vtbl = {
    a11y_uia_callback_range_value_query_interface,
    a11y_uia_callback_range_value_add_ref,
    a11y_uia_callback_range_value_release,
    a11y_uia_callback_range_value_set_value,
    a11y_uia_callback_range_value_get_value,
    a11y_uia_callback_range_value_get_read_only,
    a11y_uia_callback_range_value_get_maximum,
    a11y_uia_callback_range_value_get_minimum,
    a11y_uia_callback_range_value_get_large_change,
    a11y_uia_callback_range_value_get_small_change
};

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_window_query_interface(
    IWindowProvider *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_window_owner(self);
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (provider == 0) {
        return E_FAIL;
    }
    if (IsEqualIID(iid, &IID_IUnknown)) {
        *object = (IRawElementProviderSimple *)provider;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    if (IsEqualIID(iid, &IID_IWindowProvider)) {
        *object = self;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    /* COM identity: every interface reaches the object's others. */
    return provider != 0
        ? a11y_uia_callback_provider_query_interface(
              (IRawElementProviderSimple *)provider, iid, object)
        : E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_window_add_ref(
    IWindowProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_window_owner(self);
    return a11y_uia_callback_provider_add_ref
      ((IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_window_release(
    IWindowProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_window_owner(self);
    return a11y_uia_callback_provider_release
      ((IRawElementProviderSimple *)provider);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_window_set_visual_state(
    IWindowProvider *self,
    enum WindowVisualState state) {
    (void)self;
    (void)state;
    return UIA_E_INVALIDOPERATION;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_window_close(
    IWindowProvider *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_window_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report->window_provider_close_callback_method =
            provider->window_provider_close_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->window_provider_close_method : 0,
        2,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->window_provider_close_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->window_provider_close_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->window_provider_close_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->window_provider_close_callback_succeeded
            : 0);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_window_wait_for_input_idle(
    IWindowProvider *self,
    int milliseconds,
    BOOL *success) {
    (void)self;
    (void)milliseconds;
    if (success == 0) {
        return E_INVALIDARG;
    }
    *success = FALSE;
    return UIA_E_INVALIDOPERATION;
}

static HRESULT a11y_uia_callback_window_query(
    struct a11y_uia_callback_provider *provider,
    uint32_t method,
    uint32_t *value,
    uint32_t *report_method,
    uint32_t *report_hresult,
    uint32_t *report_succeeded) {
    uint64_t frame[6];
    uint32_t callback_result;

    if (value != 0) {
        *value = 0;
    }
    if (report_method != 0) {
        *report_method = method;
    }
    if (provider == 0 || method == 0 || value == 0
        || provider->window_query_callback == 0) {
        return E_FAIL;
    }

    frame[0] = provider->session;
    frame[1] = provider->provider;
    frame[2] = provider->object_token;
    frame[3] = 2;
    frame[4] = method;
    frame[5] = 0;
    callback_result =
        provider->window_query_callback(frame,
                                        value,
                                        provider->callback_context);
    if (report_hresult != 0) {
        *report_hresult = callback_result;
    }
    if (report_succeeded != 0) {
        *report_succeeded = (callback_result == 0);
    }
    if (provider->report != 0) {
        provider->report->full_frame_callback_called = 1;
        provider->report->full_frame_callback_succeeded =
            (callback_result == 0);
        provider->report->full_frame_simple_count += 1;
        provider->report->full_frame_session = frame[0];
        provider->report->full_frame_provider = frame[1];
        provider->report->full_frame_object_token = frame[2];
        provider->report->full_frame_interface = frame[3];
        provider->report->full_frame_method = frame[4];
        provider->report->full_frame_direction = frame[5];
        provider->report->full_frame_point_x = 0;
        provider->report->full_frame_point_y = 0;
        provider->report->full_frame_hresult = callback_result;
    }
    return (HRESULT)callback_result;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_window_get_can_maximize(
    IWindowProvider *self,
    BOOL *value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_window_owner(self);
    uint32_t raw_value = 0;
    HRESULT hr;
    if (value == 0) {
        return E_INVALIDARG;
    }
    hr = a11y_uia_callback_window_query
      (provider,
       provider != 0 ? provider->window_provider_get_can_maximize_method : 0,
       &raw_value,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_can_maximize_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_can_maximize_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_can_maximize_callback_succeeded
          : 0);
    *value = raw_value != 0 ? TRUE : FALSE;
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_window_get_can_minimize(
    IWindowProvider *self,
    BOOL *value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_window_owner(self);
    uint32_t raw_value = 0;
    HRESULT hr;
    if (value == 0) {
        return E_INVALIDARG;
    }
    hr = a11y_uia_callback_window_query
      (provider,
       provider != 0 ? provider->window_provider_get_can_minimize_method : 0,
       &raw_value,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_can_minimize_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_can_minimize_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_can_minimize_callback_succeeded
          : 0);
    *value = raw_value != 0 ? TRUE : FALSE;
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_window_get_is_modal(
    IWindowProvider *self,
    BOOL *value) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_window_owner(self);
    uint32_t raw_value = 0;
    HRESULT hr;
    if (value == 0) {
        return E_INVALIDARG;
    }
    hr = a11y_uia_callback_window_query
      (provider,
       provider != 0 ? provider->window_provider_get_is_modal_method : 0,
       &raw_value,
       provider != 0 && provider->report != 0
          ? &provider->report->window_provider_get_is_modal_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report->window_provider_get_is_modal_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report->window_provider_get_is_modal_callback_succeeded
          : 0);
    *value = raw_value != 0 ? TRUE : FALSE;
    return hr;
}

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_window_get_window_visual_state(
    IWindowProvider *self,
    enum WindowVisualState *state) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_window_owner(self);
    uint32_t raw_value = 0;
    HRESULT hr;
    if (state == 0) {
        return E_INVALIDARG;
    }
    hr = a11y_uia_callback_window_query
      (provider,
       provider != 0 ? provider->window_provider_get_visual_state_method : 0,
       &raw_value,
       provider != 0 && provider->report != 0
          ? &provider->report->window_provider_get_visual_state_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report->window_provider_get_visual_state_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_visual_state_callback_succeeded
          : 0);
    *state = (enum WindowVisualState)raw_value;
    return hr;
}

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_window_get_window_interaction_state(
    IWindowProvider *self,
    enum WindowInteractionState *state) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_window_owner(self);
    uint32_t raw_value = 0;
    HRESULT hr;
    if (state == 0) {
        return E_INVALIDARG;
    }
    hr = a11y_uia_callback_window_query
      (provider,
       provider != 0
          ? provider->window_provider_get_interaction_state_method : 0,
       &raw_value,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_interaction_state_callback_method
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_interaction_state_callback_hresult
          : 0,
       provider != 0 && provider->report != 0
          ? &provider->report
                ->window_provider_get_interaction_state_callback_succeeded
          : 0);
    *state = (enum WindowInteractionState)raw_value;
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_window_get_is_topmost(
    IWindowProvider *self,
    BOOL *value) {
    (void)self;
    if (value == 0) {
        return E_INVALIDARG;
    }
    *value = FALSE;
    return S_OK;
}

static const IWindowProviderVtbl a11y_uia_callback_window_vtbl = {
    a11y_uia_callback_window_query_interface,
    a11y_uia_callback_window_add_ref,
    a11y_uia_callback_window_release,
    a11y_uia_callback_window_set_visual_state,
    a11y_uia_callback_window_close,
    a11y_uia_callback_window_wait_for_input_idle,
    a11y_uia_callback_window_get_can_maximize,
    a11y_uia_callback_window_get_can_minimize,
    a11y_uia_callback_window_get_is_modal,
    a11y_uia_callback_window_get_window_visual_state,
    a11y_uia_callback_window_get_window_interaction_state,
    a11y_uia_callback_window_get_is_topmost
};

static HRESULT STDMETHODCALLTYPE
a11y_uia_callback_advise_events_query_interface(
    IRawElementProviderAdviseEvents *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_advise_events_owner(self);
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (provider == 0) {
        return E_FAIL;
    }
    if (IsEqualIID(iid, &IID_IUnknown)) {
        *object = (IRawElementProviderSimple *)provider;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    if (IsEqualIID(iid, &IID_IRawElementProviderAdviseEvents)) {
        *object = self;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
        return S_OK;
    }
    /* COM identity: from any of the object's interfaces every other one
       is reachable. UI Automation asks the advise-events interface for
       IRawElementProviderSimple before it registers a listener; refused,
       the subscription was dropped and no raised event was delivered. */
    return provider != 0
        ? a11y_uia_callback_provider_query_interface(
              (IRawElementProviderSimple *)provider, iid, object)
        : E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_advise_events_add_ref(
    IRawElementProviderAdviseEvents *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_advise_events_owner(self);
    return a11y_uia_callback_provider_add_ref
      ((IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_advise_events_release(
    IRawElementProviderAdviseEvents *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_advise_events_owner(self);
    return a11y_uia_callback_provider_release
      ((IRawElementProviderSimple *)provider);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_advise_events_added_impl(
    IRawElementProviderAdviseEvents *self,
    EVENTID event_id,
    SAFEARRAY *property_ids) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_advise_events_owner(self);

    (void)event_id;
    (void)property_ids;
    if (provider != 0 && provider->report != 0) {
        provider->report->advise_events_advise_callback_method =
            provider->advise_events_advise_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->advise_events_advise_method : 0,
        5,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->advise_events_advise_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->advise_events_advise_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->advise_events_advise_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->advise_events_advise_callback_succeeded
            : 0);
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_advise_events_added(
    IRawElementProviderAdviseEvents *self,
    EVENTID event_id,
    SAFEARRAY *property_ids) {
    HRESULT hr = a11y_uia_callback_advise_events_added_impl(self, event_id, property_ids);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_advise_events_owner(self);
        a11y_uia_trace("advise_events_added", owner != 0 ? owner->provider : 0, (long)event_id, hr, 0);
    }
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_advise_events_removed_impl(
    IRawElementProviderAdviseEvents *self,
    EVENTID event_id,
    SAFEARRAY *property_ids) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_advise_events_owner(self);

    (void)event_id;
    (void)property_ids;
    if (provider != 0 && provider->report != 0) {
        provider->report->advise_events_unadvise_callback_method =
            provider->advise_events_unadvise_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->advise_events_unadvise_method : 0,
        5,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->advise_events_unadvise_callback_hresult
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->advise_events_unadvise_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->advise_events_unadvise_callback_called
            : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->advise_events_unadvise_callback_succeeded
            : 0);
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_advise_events_removed(
    IRawElementProviderAdviseEvents *self,
    EVENTID event_id,
    SAFEARRAY *property_ids) {
    HRESULT hr = a11y_uia_callback_advise_events_removed_impl(self, event_id, property_ids);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_advise_events_owner(self);
        a11y_uia_trace("advise_events_removed", owner != 0 ? owner->provider : 0, (long)event_id, hr, 0);
    }
    return hr;
}

static const IRawElementProviderAdviseEventsVtbl
a11y_uia_callback_advise_events_vtbl = {
    a11y_uia_callback_advise_events_query_interface,
    a11y_uia_callback_advise_events_add_ref,
    a11y_uia_callback_advise_events_release,
    a11y_uia_callback_advise_events_added,
    a11y_uia_callback_advise_events_removed
};

static struct a11y_uia_callback_provider *
a11y_uia_callback_fragment_owner(IRawElementProviderFragment *self) {
    struct a11y_uia_callback_provider_fragment_iface *iface =
        (struct a11y_uia_callback_provider_fragment_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static struct a11y_uia_callback_provider *
a11y_uia_callback_fragment_root_owner(IRawElementProviderFragmentRoot *self) {
    struct a11y_uia_callback_provider_fragment_root_iface *iface =
        (struct a11y_uia_callback_provider_fragment_root_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static struct a11y_uia_callback_provider *
a11y_uia_callback_invoke_owner(IInvokeProvider *self) {
    struct a11y_uia_callback_provider_invoke_iface *iface =
        (struct a11y_uia_callback_provider_invoke_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static struct a11y_uia_callback_provider *
a11y_uia_callback_toggle_owner(IToggleProvider *self) {
    struct a11y_uia_callback_provider_toggle_iface *iface =
        (struct a11y_uia_callback_provider_toggle_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static struct a11y_uia_callback_provider *
a11y_uia_callback_expand_collapse_owner(IExpandCollapseProvider *self) {
    struct a11y_uia_callback_provider_expand_collapse_iface *iface =
        (struct a11y_uia_callback_provider_expand_collapse_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static struct a11y_uia_callback_provider *
a11y_uia_callback_scroll_item_owner(IScrollItemProvider *self) {
    struct a11y_uia_callback_provider_scroll_item_iface *iface =
        (struct a11y_uia_callback_provider_scroll_item_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static struct a11y_uia_callback_provider *
a11y_uia_callback_selection_item_owner(ISelectionItemProvider *self) {
    struct a11y_uia_callback_provider_selection_item_iface *iface =
        (struct a11y_uia_callback_provider_selection_item_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static struct a11y_uia_callback_provider *
a11y_uia_callback_range_value_owner(IRangeValueProvider *self) {
    struct a11y_uia_callback_provider_range_value_iface *iface =
        (struct a11y_uia_callback_provider_range_value_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static struct a11y_uia_callback_provider *
a11y_uia_callback_window_owner(IWindowProvider *self) {
    struct a11y_uia_callback_provider_window_iface *iface =
        (struct a11y_uia_callback_provider_window_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static struct a11y_uia_callback_provider *
a11y_uia_callback_advise_events_owner(
    IRawElementProviderAdviseEvents *self) {
    struct a11y_uia_callback_provider_advise_events_iface *iface =
        (struct a11y_uia_callback_provider_advise_events_iface *)self;
    return iface != 0 ? iface->owner : 0;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_query_interface(
    IRawElementProviderFragment *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_owner(self);
    if (provider == 0) {
        return E_FAIL;
    }
    return a11y_uia_callback_provider_query_interface(
        (IRawElementProviderSimple *)provider, iid, object);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_fragment_add_ref(
    IRawElementProviderFragment *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_owner(self);
    return a11y_uia_callback_provider_add_ref(
        (IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_fragment_release(
    IRawElementProviderFragment *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_owner(self);
    return a11y_uia_callback_provider_release(
        (IRawElementProviderSimple *)provider);
}

/* An element of the root's tree other than the root: the root's methods and
   callbacks, its own provider and object token, and no window of its own. */
static struct a11y_uia_callback_provider *a11y_uia_callback_provider_clone(
    struct a11y_uia_callback_provider *root,
    uint64_t provider_id,
    uint64_t object_token) {
    struct a11y_uia_callback_provider *element =
        (struct a11y_uia_callback_provider *)calloc(1, sizeof(*element));
    if (element == 0) {
        return 0;
    }
    *element = *root;
    element->fragment_iface = calloc(1, sizeof(*element->fragment_iface));
    element->fragment_root_iface = calloc(1, sizeof(*element->fragment_root_iface));
    element->invoke_iface = calloc(1, sizeof(*element->invoke_iface));
    element->toggle_iface = calloc(1, sizeof(*element->toggle_iface));
    element->expand_collapse_iface = calloc(1, sizeof(*element->expand_collapse_iface));
    element->scroll_item_iface = calloc(1, sizeof(*element->scroll_item_iface));
    element->selection_item_iface = calloc(1, sizeof(*element->selection_item_iface));
    element->range_value_iface = calloc(1, sizeof(*element->range_value_iface));
    element->window_iface = calloc(1, sizeof(*element->window_iface));
    element->advise_events_iface = calloc(1, sizeof(*element->advise_events_iface));
    if (element->fragment_iface == 0 || element->fragment_root_iface == 0
        || element->invoke_iface == 0 || element->toggle_iface == 0
        || element->expand_collapse_iface == 0 || element->scroll_item_iface == 0
        || element->selection_item_iface == 0 || element->range_value_iface == 0
        || element->window_iface == 0 || element->advise_events_iface == 0) {
        free(element->fragment_iface);
        free(element->fragment_root_iface);
        free(element->invoke_iface);
        free(element->toggle_iface);
        free(element->expand_collapse_iface);
        free(element->scroll_item_iface);
        free(element->selection_item_iface);
        free(element->range_value_iface);
        free(element->window_iface);
        free(element->advise_events_iface);
        free(element);
        return 0;
    }
    *element->fragment_iface = *root->fragment_iface;
    element->fragment_iface->owner = element;
    *element->fragment_root_iface = *root->fragment_root_iface;
    element->fragment_root_iface->owner = element;
    *element->invoke_iface = *root->invoke_iface;
    element->invoke_iface->owner = element;
    *element->toggle_iface = *root->toggle_iface;
    element->toggle_iface->owner = element;
    *element->expand_collapse_iface = *root->expand_collapse_iface;
    element->expand_collapse_iface->owner = element;
    *element->scroll_item_iface = *root->scroll_item_iface;
    element->scroll_item_iface->owner = element;
    *element->selection_item_iface = *root->selection_item_iface;
    element->selection_item_iface->owner = element;
    *element->range_value_iface = *root->range_value_iface;
    element->range_value_iface->owner = element;
    *element->window_iface = *root->window_iface;
    element->window_iface->owner = element;
    *element->advise_events_iface = *root->advise_events_iface;
    element->advise_events_iface->owner = element;
    element->refs = 1;
    element->provider = provider_id;
    element->object_token = object_token;
    element->host_hwnd = 0;
    element->report = 0;
    element->root = root;
    a11y_uia_callback_provider_add_ref((IRawElementProviderSimple *)root);
    return element;
}

/* The element of Root's tree that Provider and Object name, held for the
   caller: Root itself when they are its own. */
static struct a11y_uia_callback_provider *a11y_uia_callback_element_for(
    struct a11y_uia_callback_provider *root,
    uint64_t provider_id,
    uint64_t object_token) {
    if (provider_id == root->provider) {
        a11y_uia_callback_provider_add_ref((IRawElementProviderSimple *)root);
        return root;
    }
    return a11y_uia_callback_provider_clone(root, provider_id, object_token);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_navigate_impl(
    IRawElementProviderFragment *self,
    enum NavigateDirection direction,
    IRawElementProviderFragment **result) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_owner(self);

    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (provider != 0 && provider->navigation_callback != 0) {
        struct a11y_uia_callback_provider *root =
            provider->root != 0 ? provider->root : provider;
        uint64_t frame[3];
        uint64_t target_provider = 0;
        uint64_t target_object = 0;
        uint32_t code =
            direction == NavigateDirection_Parent ? 0u :
            direction == NavigateDirection_FirstChild ? 1u :
            direction == NavigateDirection_LastChild ? 2u :
            direction == NavigateDirection_NextSibling ? 3u :
            direction == NavigateDirection_PreviousSibling ? 4u : 99u;
        HRESULT hr;
        struct a11y_uia_callback_provider *target;

        frame[0] = provider->session;
        frame[1] = provider->provider;
        frame[2] = provider->object_token;
        hr = (HRESULT)provider->navigation_callback(
            frame, code, &target_provider, &target_object, provider->callback_context);
        if (FAILED(hr) || target_provider == 0) {
            return FAILED(hr) ? hr : S_OK;
        }
        if (target_provider == root->provider) {
            a11y_uia_callback_provider_add_ref((IRawElementProviderSimple *)root);
            *result = (IRawElementProviderFragment *)root->fragment_iface;
            return S_OK;
        }
        target = a11y_uia_callback_provider_clone(root, target_provider, target_object);
        if (target == 0) {
            return E_OUTOFMEMORY;
        }
        *result = (IRawElementProviderFragment *)target->fragment_iface;
        return S_OK;
    }
    if (provider != 0 && provider->report != 0) {
        provider->report->fragment_navigate_callback_method =
            provider->fragment_navigate_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->fragment_navigate_method : 0,
        3,
        direction == NavigateDirection_FirstChild ? 1u :
        direction == NavigateDirection_LastChild ? 2u :
        direction == NavigateDirection_NextSibling ? 3u :
        direction == NavigateDirection_PreviousSibling ? 4u : 0u,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_navigate_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_navigate_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_navigate_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_navigate_callback_succeeded : 0);
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_navigate(
    IRawElementProviderFragment *self,
    enum NavigateDirection direction,
    IRawElementProviderFragment **result) {
    HRESULT hr = a11y_uia_callback_fragment_navigate_impl(self, direction, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_fragment_owner(self);
        a11y_uia_trace("fragment_navigate", owner != 0 ? owner->provider : 0, (long)direction, hr, (long long)(result!=0&&*result!=0?a11y_uia_callback_fragment_owner(*result)->provider:0));
    }
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_runtime_id_impl(
    IRawElementProviderFragment *self,
    SAFEARRAY **result) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_owner(self);
    HRESULT hr;
    uint64_t frame[6];
    uint32_t value_kind = 0;
    uint32_t items_used = 0;
    uint32_t items[8];

    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (provider != 0 && provider->report != 0) {
        provider->report->fragment_runtime_id_callback_method =
            provider->fragment_runtime_id_method;
    }
    hr = a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->fragment_runtime_id_method : 0,
        3,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_runtime_id_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_runtime_id_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_runtime_id_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_runtime_id_callback_succeeded : 0);
    if (SUCCEEDED(hr) && provider != 0 &&
        provider->uint32_array_callback != 0) {
        LONG *array_data = 0;
        LONG index;

        memset(items, 0, sizeof(items));
        frame[0] = provider->session;
        frame[1] = provider->provider;
        frame[2] = provider->object_token;
        frame[3] = 3;
        frame[4] = provider->fragment_runtime_id_method;
        frame[5] = 0;
        hr = (HRESULT)provider->uint32_array_callback(
            frame,
            &value_kind,
            items,
            (uint32_t)(sizeof(items) / sizeof(items[0])),
            &items_used,
            provider->callback_context);
        if (FAILED(hr)) {
            return hr;
        }
        if (value_kind != 2 || items_used == 0 ||
            items_used > (uint32_t)(sizeof(items) / sizeof(items[0])) ||
            items_used > (uint32_t)LONG_MAX) {
            return E_FAIL;
        }
        /* The fragment root a window hosts answers no id of its own: UIA
           takes the window's. Its reply names it as its own root
           (session, root, node with node = root). */
        if (items_used == 3 && items[1] == items[2]) {
            *result = 0;
            return S_OK;
        }
        /* UI Automation's contract for a fragment element: UiaAppendRuntimeId
           first, then values unique within the fragment. UIA prefixes the
           host window's own id, which makes the whole id unique and ties the
           element -- and every event raised on it -- to that window. Without
           the prefix the tree still walks, but clients never hear the
           element's events. */
        *result = SafeArrayCreateVector(VT_I4, 0, (ULONG)items_used + 1);
        if (*result == 0) {
            return E_OUTOFMEMORY;
        }
        hr = SafeArrayAccessData(*result, (void **)&array_data);
        if (FAILED(hr) || array_data == 0) {
            SafeArrayDestroy(*result);
            *result = 0;
            return FAILED(hr) ? hr : E_FAIL;
        }
        array_data[0] = UiaAppendRuntimeId;
        for (index = 0; index < (LONG)items_used; index++) {
            if (items[index] > (uint32_t)LONG_MAX) {
                SafeArrayUnaccessData(*result);
                SafeArrayDestroy(*result);
                *result = 0;
                return E_FAIL;
            }
            array_data[index + 1] = (LONG)items[index];
        }
        hr = SafeArrayUnaccessData(*result);
        if (FAILED(hr)) {
            SafeArrayDestroy(*result);
            *result = 0;
            return hr;
        }
    }
    return hr;
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_runtime_id(
    IRawElementProviderFragment *self,
    SAFEARRAY **result) {
    HRESULT hr = a11y_uia_callback_fragment_runtime_id_impl(self, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_fragment_owner(self);
        a11y_uia_trace("fragment_runtime_id", owner != 0 ? owner->provider : 0, 0, hr, a11y_uia_trace_array_length(result!=0?*result:0));
    }
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_bounding_rectangle_impl(
    IRawElementProviderFragment *self,
    struct UiaRect *result) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_owner(self);
    HRESULT hr;
    uint64_t frame[6];
    double left = 0.0;
    double top = 0.0;
    double width = 0.0;
    double height = 0.0;

    if (result == 0) {
        return E_INVALIDARG;
    }
    result->left = 0.0;
    result->top = 0.0;
    result->width = 0.0;
    result->height = 0.0;
    if (provider != 0 && provider->report != 0) {
        provider->report->fragment_bounding_rectangle_callback_method =
            provider->fragment_bounding_rectangle_method;
    }
    hr = a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->fragment_bounding_rectangle_method : 0,
        3,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_bounding_rectangle_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_bounding_rectangle_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_bounding_rectangle_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_bounding_rectangle_callback_succeeded : 0);
    if (SUCCEEDED(hr) && provider != 0 &&
        provider->rectangle_callback != 0) {
        frame[0] = provider->session;
        frame[1] = provider->provider;
        frame[2] = provider->object_token;
        frame[3] = 3;
        frame[4] = provider->fragment_bounding_rectangle_method;
        frame[5] = 0;
        hr = (HRESULT)provider->rectangle_callback(
            frame, &left, &top, &width, &height,
            provider->callback_context);
        if (SUCCEEDED(hr)) {
            a11y_uia_client_to_screen(provider, &left, &top);
            result->left = left;
            result->top = top;
            result->width = width;
            result->height = height;
        }
    }
    return hr;
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_bounding_rectangle(
    IRawElementProviderFragment *self,
    struct UiaRect *result) {
    HRESULT hr = a11y_uia_callback_fragment_bounding_rectangle_impl(self, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_fragment_owner(self);
        a11y_uia_trace("fragment_bounding_rectangle", owner != 0 ? owner->provider : 0, 0, hr, (long long)(result!=0?result->width:-1));
    }
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_embedded_roots_impl(
    IRawElementProviderFragment *self,
    SAFEARRAY **result) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_owner(self);

    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (provider != 0 && provider->report != 0) {
        provider->report->fragment_embedded_roots_callback_method =
            provider->fragment_embedded_roots_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->fragment_embedded_roots_method : 0,
        3,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_embedded_roots_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_embedded_roots_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_embedded_roots_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_embedded_roots_callback_succeeded : 0);
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_embedded_roots(
    IRawElementProviderFragment *self,
    SAFEARRAY **result) {
    HRESULT hr = a11y_uia_callback_fragment_embedded_roots_impl(self, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_fragment_owner(self);
        a11y_uia_trace("fragment_embedded_roots", owner != 0 ? owner->provider : 0, 0, hr, a11y_uia_trace_array_length(result!=0?*result:0));
    }
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_set_focus_impl(
    IRawElementProviderFragment *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_owner(self);

    if (provider != 0 && provider->report != 0) {
        provider->report->fragment_set_focus_callback_method =
            provider->fragment_set_focus_method;
    }
    return a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->fragment_set_focus_method : 0,
        3,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_set_focus_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_set_focus_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_set_focus_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_set_focus_callback_succeeded : 0);
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_set_focus(
    IRawElementProviderFragment *self) {
    HRESULT hr = a11y_uia_callback_fragment_set_focus_impl(self);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_fragment_owner(self);
        a11y_uia_trace("fragment_set_focus", owner != 0 ? owner->provider : 0, 0, hr, 0);
    }
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_root_impl(
    IRawElementProviderFragment *self,
    IRawElementProviderFragmentRoot **result) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_owner(self);
    HRESULT hr;

    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (provider != 0 && provider->report != 0) {
        provider->report->fragment_root_callback_method =
            provider->fragment_root_method;
    }
    hr = a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->fragment_root_method : 0,
        3,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_root_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_root_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_root_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->fragment_root_callback_succeeded : 0);
    if (SUCCEEDED(hr) && provider != 0) {
        struct a11y_uia_callback_provider *root =
            provider->root != 0 ? provider->root : provider;
        if (root->fragment_root_iface != 0) {
            *result = (IRawElementProviderFragmentRoot *)root->fragment_root_iface;
            IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)root);
        }
    }
    return hr;
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_root(
    IRawElementProviderFragment *self,
    IRawElementProviderFragmentRoot **result) {
    HRESULT hr = a11y_uia_callback_fragment_root_impl(self, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_fragment_owner(self);
        a11y_uia_trace("fragment_root", owner != 0 ? owner->provider : 0, 0, hr, (long long)(result!=0&&*result!=0?a11y_uia_callback_fragment_root_owner(*result)->provider:0));
    }
    return hr;
}

static const IRawElementProviderFragmentVtbl
a11y_uia_callback_fragment_vtbl = {
    a11y_uia_callback_fragment_query_interface,
    a11y_uia_callback_fragment_add_ref,
    a11y_uia_callback_fragment_release,
    a11y_uia_callback_fragment_navigate,
    a11y_uia_callback_fragment_runtime_id,
    a11y_uia_callback_fragment_bounding_rectangle,
    a11y_uia_callback_fragment_embedded_roots,
    a11y_uia_callback_fragment_set_focus,
    a11y_uia_callback_fragment_root
};

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_fragment_root_query_interface(
    IRawElementProviderFragmentRoot *self,
    REFIID iid,
    void **object) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_root_owner(self);
    if (provider == 0) {
        return E_FAIL;
    }
    return a11y_uia_callback_provider_query_interface(
        (IRawElementProviderSimple *)provider, iid, object);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_fragment_root_add_ref(
    IRawElementProviderFragmentRoot *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_root_owner(self);
    return a11y_uia_callback_provider_add_ref(
        (IRawElementProviderSimple *)provider);
}

static ULONG STDMETHODCALLTYPE a11y_uia_callback_fragment_root_release(
    IRawElementProviderFragmentRoot *self) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_root_owner(self);
    return a11y_uia_callback_provider_release(
        (IRawElementProviderSimple *)provider);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_root_from_point_impl(
    IRawElementProviderFragmentRoot *self,
    double x,
    double y,
    IRawElementProviderFragment **result) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_root_owner(self);
    HRESULT hr;

    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (provider != 0 && provider->report != 0) {
        provider->report->root_from_point_callback_method =
            provider->root_from_point_method;
    }
    hr = a11y_uia_callback_provider_dispatch_with_point(
        provider,
        provider != 0 ? provider->root_from_point_method : 0,
        4,
        0,
        (int64_t)x,
        (int64_t)y,
        provider != 0 && provider->report != 0
            ? &provider->report->root_from_point_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->root_from_point_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->root_from_point_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->root_from_point_callback_succeeded : 0);
    if (SUCCEEDED(hr) && provider != 0 && provider->navigation_callback != 0) {
        /* The element at the point, asked of the tree (direction 6) in the
           window's client coordinates; none means the fragment root. */
        uint64_t frame[5];
        uint64_t target_provider = 0;
        uint64_t target_object = 0;
        struct a11y_uia_callback_provider *target;
        POINT point;

        point.x = (LONG)x;
        point.y = (LONG)y;
        if (provider->host_hwnd != 0) {
            ScreenToClient(provider->host_hwnd, &point);
        }
        frame[0] = provider->session;
        frame[1] = provider->provider;
        frame[2] = provider->object_token;
        frame[3] = (uint64_t)(int64_t)point.x;
        frame[4] = (uint64_t)(int64_t)point.y;
        hr = (HRESULT)provider->navigation_callback(
            frame, 6u, &target_provider, &target_object, provider->callback_context);
        if (SUCCEEDED(hr) && target_provider != 0) {
            target = a11y_uia_callback_element_for(provider, target_provider, target_object);
            if (target == 0) {
                return E_OUTOFMEMORY;
            }
            *result = (IRawElementProviderFragment *)target->fragment_iface;
            return S_OK;
        }
        if (FAILED(hr)) {
            return hr;
        }
    }
    if (SUCCEEDED(hr) && provider != 0 && provider->fragment_iface != 0) {
        *result = (IRawElementProviderFragment *)provider->fragment_iface;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
    }
    return hr;
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_root_from_point(
    IRawElementProviderFragmentRoot *self,
    double x,
    double y,
    IRawElementProviderFragment **result) {
    HRESULT hr = a11y_uia_callback_root_from_point_impl(self, x, y, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_fragment_root_owner(self);
        a11y_uia_trace("root_from_point", owner != 0 ? owner->provider : 0, (long)x, hr, (long long)(result!=0&&*result!=0?a11y_uia_callback_fragment_owner(*result)->provider:0));
    }
    return hr;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_callback_root_get_focus_impl(
    IRawElementProviderFragmentRoot *self,
    IRawElementProviderFragment **result) {
    struct a11y_uia_callback_provider *provider =
        a11y_uia_callback_fragment_root_owner(self);
    HRESULT hr;

    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (provider != 0 && provider->report != 0) {
        provider->report->root_get_focus_callback_method =
            provider->root_get_focus_method;
    }
    hr = a11y_uia_callback_provider_dispatch(
        provider,
        provider != 0 ? provider->root_get_focus_method : 0,
        4,
        0,
        provider != 0 && provider->report != 0
            ? &provider->report->root_get_focus_callback_hresult : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->root_get_focus_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->root_get_focus_callback_called : 0,
        provider != 0 && provider->report != 0
            ? &provider->report->root_get_focus_callback_succeeded : 0);
    if (SUCCEEDED(hr) && provider != 0 && provider->navigation_callback != 0) {
        /* The focused element, asked of the tree (direction 5); none means
           the focus is not inside this root. */
        uint64_t frame[3];
        uint64_t target_provider = 0;
        uint64_t target_object = 0;
        struct a11y_uia_callback_provider *target;

        frame[0] = provider->session;
        frame[1] = provider->provider;
        frame[2] = provider->object_token;
        hr = (HRESULT)provider->navigation_callback(
            frame, 5u, &target_provider, &target_object, provider->callback_context);
        if (FAILED(hr) || target_provider == 0) {
            return FAILED(hr) ? hr : S_OK;
        }
        target = a11y_uia_callback_element_for(provider, target_provider, target_object);
        if (target == 0) {
            return E_OUTOFMEMORY;
        }
        *result = (IRawElementProviderFragment *)target->fragment_iface;
        return S_OK;
    }
    if (SUCCEEDED(hr) && provider != 0 && provider->fragment_iface != 0) {
        *result = (IRawElementProviderFragment *)provider->fragment_iface;
        IRawElementProviderSimple_AddRef((IRawElementProviderSimple *)provider);
    }
    return hr;
}

/* Traced under A11YKIT_TRACE: what UI Automation asks, and the answer. */
static HRESULT STDMETHODCALLTYPE a11y_uia_callback_root_get_focus(
    IRawElementProviderFragmentRoot *self,
    IRawElementProviderFragment **result) {
    HRESULT hr = a11y_uia_callback_root_get_focus_impl(self, result);
    if (a11y_uia_tracing()) {
        struct a11y_uia_callback_provider *owner = a11y_uia_callback_fragment_root_owner(self);
        a11y_uia_trace("root_get_focus", owner != 0 ? owner->provider : 0, 0, hr, (long long)(result!=0&&*result!=0?a11y_uia_callback_fragment_owner(*result)->provider:0));
    }
    return hr;
}

static const IRawElementProviderFragmentRootVtbl
a11y_uia_callback_fragment_root_vtbl = {
    a11y_uia_callback_fragment_root_query_interface,
    a11y_uia_callback_fragment_root_add_ref,
    a11y_uia_callback_fragment_root_release,
    a11y_uia_callback_root_from_point,
    a11y_uia_callback_root_get_focus
};

static LRESULT CALLBACK a11y_uia_probe_window_proc(HWND hwnd,
                                                   UINT message,
                                                   WPARAM wparam,
                                                   LPARAM lparam) {
    struct a11y_uia_host_window_probe *report;

    report = (struct a11y_uia_host_window_probe *)
        GetWindowLongPtrW(hwnd, GWLP_USERDATA);

    if (message == WM_GETOBJECT) {
        if (report != 0) {
            report->wm_getobject_sent = 1;
            if (lparam == UiaRootObjectId) {
                LRESULT result;
                report->uia_root_object_id_matched = 1;
                report->return_raw_element_provider_called = 1;
                result = UiaReturnRawElementProvider(hwnd, wparam, lparam, 0);
                report->return_raw_element_provider_lresult = (int32_t)result;
                report->null_provider_returned_zero = (result == 0);
                return result;
            }
        }
    }

    return DefWindowProcW(hwnd, message, wparam, lparam);
}

static LRESULT CALLBACK a11y_uia_minimal_provider_probe_window_proc(
    HWND hwnd,
    UINT message,
    WPARAM wparam,
    LPARAM lparam) {
    struct a11y_uia_minimal_provider_window_context *context;

    context = (struct a11y_uia_minimal_provider_window_context *)
        GetWindowLongPtrW(hwnd, GWLP_USERDATA);

    if (message == WM_GETOBJECT) {
        if (context != 0 && context->report != 0) {
            context->report->wm_getobject_sent = 1;
            if (lparam == UiaRootObjectId) {
                LRESULT result;
                context->report->uia_root_object_id_matched = 1;
                context->report->return_raw_element_provider_called = 1;
                result = UiaReturnRawElementProvider
                    (hwnd, wparam, lparam, context->provider);
                context->report->return_raw_element_provider_lresult =
                    (int32_t)result;
                context->report->return_raw_element_provider_nonzero =
                    (result != 0);
                return result;
            }
        }
    }

    return DefWindowProcW(hwnd, message, wparam, lparam);
}

static LRESULT CALLBACK a11y_uia_callback_provider_probe_window_proc(
    HWND hwnd,
    UINT message,
    WPARAM wparam,
    LPARAM lparam) {
    struct a11y_uia_callback_provider_window_context *context;

    context = (struct a11y_uia_callback_provider_window_context *)
        GetWindowLongPtrW(hwnd, GWLP_USERDATA);

    if (message == WM_GETOBJECT) {
        if (context != 0 && context->report != 0) {
            context->report->wm_getobject_sent = 1;
            if (lparam == UiaRootObjectId) {
                LRESULT result;
                context->report->uia_root_object_id_matched = 1;
                context->report->return_raw_element_provider_called = 1;
                result = UiaReturnRawElementProvider
                    (hwnd, wparam, lparam, context->provider);
                context->report->return_raw_element_provider_lresult =
                    (int32_t)result;
                context->report->return_raw_element_provider_nonzero =
                    (result != 0);
                return result;
            }
        }
    }

    return DefWindowProcW(hwnd, message, wparam, lparam);
}

/* ------------------------------------------------------------------------
   TextPattern: a node's text, by character, word, line and paragraph, as
   Narrator reads it. Offsets are in UTF-16 code units; the text is asked of
   the application anew on each call, so a range never outlives its text.
   ------------------------------------------------------------------------ */

#ifndef UIA_TextPatternId
#define UIA_TextPatternId 10014
#endif
#ifndef UIA_IsReadOnlyAttributeId
#define UIA_IsReadOnlyAttributeId 40015
#endif
#ifndef UIA_E_ELEMENTNOTAVAILABLE
#define UIA_E_ELEMENTNOTAVAILABLE ((HRESULT)0x80040201L)
#endif
#ifndef UIA_E_INVALIDOPERATION
#define UIA_E_INVALIDOPERATION ((HRESULT)0x80131509L)
#endif

#define A11Y_UIA_TEXT_BYTES 65536u

struct a11y_uia_text_pattern {
    const ITextProviderVtbl *lpVtbl;
    volatile LONG refs;
    struct a11y_uia_callback_provider *provider;
};

struct a11y_uia_text_range {
    const ITextRangeProviderVtbl *lpVtbl;
    volatile LONG refs;
    struct a11y_uia_callback_provider *provider;
    int start;
    int end;
};

static const ITextProviderVtbl a11y_uia_text_pattern_vtbl;
static const ITextRangeProviderVtbl a11y_uia_text_range_vtbl;

#define A11Y_UIA_MAX_LINES 256
#if defined(_MSC_VER)
#define A11Y_UIA_THREAD_LOCAL __declspec(thread)
#else
#define A11Y_UIA_THREAD_LOCAL __thread
#endif

/* The lines of the node whose text was fetched last on this thread: what
   a text unit of a line is, until the next fetch. No lines is one line. */
struct a11y_uia_lines {
    int count;
    uint32_t starts[A11Y_UIA_MAX_LINES];
    double rects[4 * A11Y_UIA_MAX_LINES];
};
static A11Y_UIA_THREAD_LOCAL struct a11y_uia_lines a11y_uia_current_lines;

static void a11y_uia_lines_fetch(struct a11y_uia_callback_provider *provider) {
    uint64_t frame[6];
    uint32_t count;
    a11y_uia_current_lines.count = 0;
    if (provider == 0 || a11y_uia_lines_fn == 0) {
        return;
    }
    frame[0] = provider->session;
    frame[1] = provider->provider;
    frame[2] = provider->object_token;
    frame[3] = 0;
    frame[4] = 0;
    frame[5] = 0;
    count = a11y_uia_lines_fn(frame, a11y_uia_current_lines.starts, a11y_uia_current_lines.rects,
                              A11Y_UIA_MAX_LINES, provider->callback_context);
    a11y_uia_current_lines.count = count > A11Y_UIA_MAX_LINES ? A11Y_UIA_MAX_LINES : (int)count;
}

/* The line of the current lines holding Offset, 0 for the first. */
static int a11y_uia_line_of(int offset) {
    int line = 0;
    int index;
    for (index = 1; index < a11y_uia_current_lines.count; ++index) {
        if ((int)a11y_uia_current_lines.starts[index] > offset) {
            break;
        }
        line = index;
    }
    return line;
}

/* The node's text, caret and selection; Text, when asked for, is the
   caller's to free. Answers 1 for a node with text. */
static int a11y_uia_text_fetch(struct a11y_uia_callback_provider *provider,
                               WCHAR **text, int *length, int *caret,
                               int *first, int *last) {
    uint64_t frame[6];
    char *utf8;
    uint32_t used = 0, caret_code = 0, first_code = 0, last_code = 0;
    int units;
    WCHAR *wide;

    if (text != 0) {
        *text = 0;
    }
    if (length != 0) {
        *length = 0;
    }
    if (provider == 0 || a11y_uia_text_query_fn == 0) {
        return 0;
    }
    utf8 = (char *)malloc(A11Y_UIA_TEXT_BYTES);
    if (utf8 == 0) {
        return 0;
    }
    frame[0] = provider->session;
    frame[1] = provider->provider;
    frame[2] = provider->object_token;
    frame[3] = 0;
    frame[4] = 0;
    frame[5] = 0;
    if (a11y_uia_text_query_fn(frame, utf8, A11Y_UIA_TEXT_BYTES, &used, &caret_code,
                               &first_code, &last_code, provider->callback_context) != 1
        || used > A11Y_UIA_TEXT_BYTES) {
        free(utf8);
        return 0;
    }
    units = used == 0 ? 0 : MultiByteToWideChar(CP_UTF8, 0, utf8, (int)used, 0, 0);
    if (units < 0) {
        units = 0;
    }
    if (length != 0) {
        *length = units;
    }
    if (caret != 0) {
        *caret = (caret_code == 0u || caret_code - 1u > (uint32_t)units) ? -1 : (int)(caret_code - 1u);
    }
    if (first != 0) {
        *first = first_code > (uint32_t)units ? units : (int)first_code;
    }
    if (last != 0) {
        *last = last_code > (uint32_t)units ? units : (int)last_code;
        if (first != 0 && *last < *first) {
            *last = *first;
        }
    }
    if (text != 0) {
        wide = (WCHAR *)calloc((size_t)units + 1u, sizeof(WCHAR));
        if (wide == 0) {
            free(utf8);
            return 0;
        }
        if (units > 0) {
            MultiByteToWideChar(CP_UTF8, 0, utf8, (int)used, wide, units);
        }
        *text = wide;
    }
    free(utf8);
    a11y_uia_lines_fetch(provider);
    return 1;
}

static int a11y_uia_text_is_space(WCHAR item) {
    return item == L' ' || item == L'\t' || item == L'\n' || item == L'\r'
        || item == 0x00A0 || item == 0x2028 || item == 0x2029;
}

/* Whether a unit of text starts at Offset; the start and the end always
   count. A character does not start inside a surrogate pair, a word starts
   after blanks, a line or paragraph after a line break; a node's text has
   one format and is one page. */
static int a11y_uia_text_is_boundary(const WCHAR *text, int length, int offset,
                                     enum TextUnit unit) {
    if (offset <= 0 || offset >= length) {
        return 1;
    }
    switch (unit) {
        case TextUnit_Character:
            return !(text[offset] >= 0xDC00 && text[offset] <= 0xDFFF
                     && text[offset - 1] >= 0xD800 && text[offset - 1] <= 0xDBFF);
        case TextUnit_Word:
            return a11y_uia_text_is_space(text[offset - 1]) && !a11y_uia_text_is_space(text[offset]);
        case TextUnit_Line:
            if (a11y_uia_current_lines.count > 0) {
                int index;
                for (index = 0; index < a11y_uia_current_lines.count; ++index) {
                    if ((int)a11y_uia_current_lines.starts[index] == offset) {
                        return 1;
                    }
                }
                return 0;
            }
            /* fall through: without lines, a line ends at a line break */
        case TextUnit_Paragraph:
            return text[offset - 1] == L'\n' || text[offset - 1] == 0x2028 || text[offset - 1] == 0x2029;
        default:
            return 0;
    }
}

static int a11y_uia_text_next(const WCHAR *text, int length, int offset, enum TextUnit unit) {
    int next = offset + 1;
    if (offset >= length) {
        return length;
    }
    while (next < length && !a11y_uia_text_is_boundary(text, length, next, unit)) {
        ++next;
    }
    return next;
}

static int a11y_uia_text_previous(const WCHAR *text, int length, int offset, enum TextUnit unit) {
    int previous = offset - 1;
    if (offset <= 0) {
        return 0;
    }
    while (previous > 0 && !a11y_uia_text_is_boundary(text, length, previous, unit)) {
        --previous;
    }
    return previous;
}

static HRESULT a11y_uia_text_range_new(struct a11y_uia_callback_provider *provider,
                                       int start, int end,
                                       ITextRangeProvider **result) {
    struct a11y_uia_text_range *range;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    range = (struct a11y_uia_text_range *)calloc(1, sizeof(*range));
    if (range == 0) {
        return E_OUTOFMEMORY;
    }
    range->lpVtbl = &a11y_uia_text_range_vtbl;
    range->refs = 1;
    range->provider = provider;
    range->start = start;
    range->end = end < start ? start : end;
    a11y_uia_callback_provider_add_ref((IRawElementProviderSimple *)provider);
    *result = (ITextRangeProvider *)range;
    return S_OK;
}

/* A one-element array of Range, which the array then holds. */
static HRESULT a11y_uia_text_array_of(ITextRangeProvider *range, SAFEARRAY **result) {
    SAFEARRAY *array;
    LONG index = 0;
    HRESULT hr;
    *result = 0;
    array = SafeArrayCreateVector(VT_UNKNOWN, 0, range != 0 ? 1 : 0);
    if (array == 0) {
        if (range != 0) {
            ITextRangeProvider_Release(range);
        }
        return E_OUTOFMEMORY;
    }
    if (range != 0) {
        hr = SafeArrayPutElement(array, &index, (IUnknown *)range);
        ITextRangeProvider_Release(range);
        if (FAILED(hr)) {
            SafeArrayDestroy(array);
            return hr;
        }
    }
    *result = array;
    return S_OK;
}

/* --- ITextProvider ------------------------------------------------------ */

static HRESULT a11y_uia_text_pattern_create(
    struct a11y_uia_callback_provider *provider, IUnknown **result) {
    struct a11y_uia_text_pattern *pattern =
        (struct a11y_uia_text_pattern *)calloc(1, sizeof(*pattern));
    if (pattern == 0) {
        return E_OUTOFMEMORY;
    }
    pattern->lpVtbl = &a11y_uia_text_pattern_vtbl;
    pattern->refs = 1;
    pattern->provider = provider;
    a11y_uia_callback_provider_add_ref((IRawElementProviderSimple *)provider);
    *result = (IUnknown *)pattern;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_pattern_query_interface(
    ITextProvider *self, REFIID iid, void **object) {
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (IsEqualIID(iid, &IID_IUnknown) || IsEqualIID(iid, &IID_ITextProvider)) {
        *object = self;
        ITextProvider_AddRef(self);
        return S_OK;
    }
    return E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_text_pattern_add_ref(ITextProvider *self) {
    return (ULONG)InterlockedIncrement(&((struct a11y_uia_text_pattern *)self)->refs);
}

static ULONG STDMETHODCALLTYPE a11y_uia_text_pattern_release(ITextProvider *self) {
    struct a11y_uia_text_pattern *pattern = (struct a11y_uia_text_pattern *)self;
    LONG refs = InterlockedDecrement(&pattern->refs);
    if (refs == 0) {
        a11y_uia_callback_provider_release((IRawElementProviderSimple *)pattern->provider);
        free(pattern);
    }
    return (ULONG)refs;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_pattern_get_selection(
    ITextProvider *self, SAFEARRAY **result) {
    struct a11y_uia_text_pattern *pattern = (struct a11y_uia_text_pattern *)self;
    ITextRangeProvider *range = 0;
    int caret = -1, first = 0, last = 0;
    HRESULT hr;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (!a11y_uia_text_fetch(pattern->provider, 0, 0, &caret, &first, &last)) {
        return UIA_E_ELEMENTNOTAVAILABLE;
    }
    if (last > first) {
        hr = a11y_uia_text_range_new(pattern->provider, first, last, &range);
    } else if (caret >= 0) {
        hr = a11y_uia_text_range_new(pattern->provider, caret, caret, &range);
    } else {
        hr = S_OK;
    }
    if (FAILED(hr)) {
        return hr;
    }
    return a11y_uia_text_array_of(range, result);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_pattern_get_visible_ranges(
    ITextProvider *self, SAFEARRAY **result) {
    struct a11y_uia_text_pattern *pattern = (struct a11y_uia_text_pattern *)self;
    ITextRangeProvider *range = 0;
    int length = 0;
    HRESULT hr;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (!a11y_uia_text_fetch(pattern->provider, 0, &length, 0, 0, 0)) {
        return UIA_E_ELEMENTNOTAVAILABLE;
    }
    hr = a11y_uia_text_range_new(pattern->provider, 0, length, &range);
    if (FAILED(hr)) {
        return hr;
    }
    return a11y_uia_text_array_of(range, result);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_pattern_range_from_child(
    ITextProvider *self, IRawElementProviderSimple *child, ITextRangeProvider **result) {
    (void)self;
    (void)child;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    /* A node's text has no elements inside it. */
    return E_INVALIDARG;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_pattern_range_from_point(
    ITextProvider *self, struct UiaPoint point, ITextRangeProvider **result) {
    struct a11y_uia_text_pattern *pattern = (struct a11y_uia_text_pattern *)self;
    (void)point;
    if (result == 0) {
        return E_INVALIDARG;
    }
    return a11y_uia_text_range_new(pattern->provider, 0, 0, result);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_pattern_get_document_range(
    ITextProvider *self, ITextRangeProvider **result) {
    struct a11y_uia_text_pattern *pattern = (struct a11y_uia_text_pattern *)self;
    int length = 0;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (!a11y_uia_text_fetch(pattern->provider, 0, &length, 0, 0, 0)) {
        return UIA_E_ELEMENTNOTAVAILABLE;
    }
    return a11y_uia_text_range_new(pattern->provider, 0, length, result);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_pattern_get_supported_text_selection(
    ITextProvider *self, enum SupportedTextSelection *result) {
    (void)self;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = SupportedTextSelection_Single;
    return S_OK;
}

static const ITextProviderVtbl a11y_uia_text_pattern_vtbl = {
    a11y_uia_text_pattern_query_interface,
    a11y_uia_text_pattern_add_ref,
    a11y_uia_text_pattern_release,
    a11y_uia_text_pattern_get_selection,
    a11y_uia_text_pattern_get_visible_ranges,
    a11y_uia_text_pattern_range_from_child,
    a11y_uia_text_pattern_range_from_point,
    a11y_uia_text_pattern_get_document_range,
    a11y_uia_text_pattern_get_supported_text_selection
};

/* --- ITextRangeProvider ------------------------------------------------- */

static struct a11y_uia_text_range *a11y_uia_text_range_of(ITextRangeProvider *range) {
    return (range != 0 && range->lpVtbl == &a11y_uia_text_range_vtbl)
        ? (struct a11y_uia_text_range *)range : 0;
}

/* Range's endpoints, cut to the text as it is now. */
static void a11y_uia_text_range_clamp(struct a11y_uia_text_range *range, int length) {
    if (range->start > length) {
        range->start = length;
    }
    if (range->end > length) {
        range->end = length;
    }
    if (range->start < 0) {
        range->start = 0;
    }
    if (range->end < range->start) {
        range->end = range->start;
    }
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_query_interface(
    ITextRangeProvider *self, REFIID iid, void **object) {
    if (object == 0) {
        return E_INVALIDARG;
    }
    *object = 0;
    if (IsEqualIID(iid, &IID_IUnknown) || IsEqualIID(iid, &IID_ITextRangeProvider)) {
        *object = self;
        ITextRangeProvider_AddRef(self);
        return S_OK;
    }
    return E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE a11y_uia_text_range_add_ref(ITextRangeProvider *self) {
    return (ULONG)InterlockedIncrement(&((struct a11y_uia_text_range *)self)->refs);
}

static ULONG STDMETHODCALLTYPE a11y_uia_text_range_release(ITextRangeProvider *self) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    LONG refs = InterlockedDecrement(&range->refs);
    if (refs == 0) {
        a11y_uia_callback_provider_release((IRawElementProviderSimple *)range->provider);
        free(range);
    }
    return (ULONG)refs;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_clone(
    ITextRangeProvider *self, ITextRangeProvider **result) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    return a11y_uia_text_range_new(range->provider, range->start, range->end, result);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_compare(
    ITextRangeProvider *self, ITextRangeProvider *other, BOOL *result) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    struct a11y_uia_text_range *target = a11y_uia_text_range_of(other);
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = target != 0 && target->provider == range->provider
        && target->start == range->start && target->end == range->end;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_compare_endpoints(
    ITextRangeProvider *self, enum TextPatternRangeEndpoint endpoint,
    ITextRangeProvider *other, enum TextPatternRangeEndpoint other_endpoint, int *result) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    struct a11y_uia_text_range *target = a11y_uia_text_range_of(other);
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (target == 0 || target->provider != range->provider) {
        return E_INVALIDARG;
    }
    *result = (endpoint == TextPatternRangeEndpoint_Start ? range->start : range->end)
        - (other_endpoint == TextPatternRangeEndpoint_Start ? target->start : target->end);
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_expand_to_enclosing_unit(
    ITextRangeProvider *self, enum TextUnit unit) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    WCHAR *text = 0;
    int length = 0;
    if (!a11y_uia_text_fetch(range->provider, &text, &length, 0, 0, 0)) {
        return UIA_E_ELEMENTNOTAVAILABLE;
    }
    a11y_uia_text_range_clamp(range, length);
    if (unit == TextUnit_Format || unit == TextUnit_Page || unit == TextUnit_Document) {
        range->start = 0;
        range->end = length;
    } else {
        if (!a11y_uia_text_is_boundary(text, length, range->start, unit)) {
            range->start = a11y_uia_text_previous(text, length, range->start, unit);
        }
        if (range->start == length && length > 0) {
            range->start = a11y_uia_text_previous(text, length, length, unit);
        }
        range->end = a11y_uia_text_next(text, length, range->start, unit);
    }
    free(text);
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_find_attribute(
    ITextRangeProvider *self, TEXTATTRIBUTEID attribute, VARIANT value, BOOL backward,
    ITextRangeProvider **result) {
    (void)self;
    (void)attribute;
    (void)value;
    (void)backward;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_find_text(
    ITextRangeProvider *self, BSTR wanted, BOOL backward, BOOL ignore_case,
    ITextRangeProvider **result) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    WCHAR *text = 0;
    int length = 0, size, at, index, found = -1;
    if (result == 0 || wanted == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (!a11y_uia_text_fetch(range->provider, &text, &length, 0, 0, 0)) {
        return UIA_E_ELEMENTNOTAVAILABLE;
    }
    a11y_uia_text_range_clamp(range, length);
    size = (int)SysStringLen(wanted);
    for (at = backward ? range->end - size : range->start;
         size > 0 && at >= range->start && at + size <= range->end;
         at += backward ? -1 : 1) {
        for (index = 0; index < size; ++index) {
            WCHAR a = text[at + index], b = wanted[index];
            if (ignore_case) {
                a = (WCHAR)towlower(a);
                b = (WCHAR)towlower(b);
            }
            if (a != b) {
                break;
            }
        }
        if (index == size) {
            found = at;
            break;
        }
    }
    free(text);
    return found < 0 ? S_OK : a11y_uia_text_range_new(range->provider, found, found + size, result);
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_get_attribute_value(
    ITextRangeProvider *self, TEXTATTRIBUTEID attribute, VARIANT *result) {
    IUnknown *not_supported = 0;
    HRESULT hr;
    (void)self;
    if (result == 0) {
        return E_INVALIDARG;
    }
    VariantInit(result);
    if (attribute == UIA_IsReadOnlyAttributeId) {
        V_VT(result) = VT_BOOL;
        V_BOOL(result) = VARIANT_TRUE;
        return S_OK;
    }
    hr = UiaGetReservedNotSupportedValue(&not_supported);
    if (FAILED(hr)) {
        return hr;
    }
    V_VT(result) = VT_UNKNOWN;
    V_UNKNOWN(result) = not_supported;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_get_bounding_rectangles(
    ITextRangeProvider *self, SAFEARRAY **result) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    struct UiaRect bounds;
    SAFEARRAY *array;
    double *items;
    HRESULT hr;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    memset(&bounds, 0, sizeof(bounds));
    /* The rectangles of the lines the run takes, or of the line of an empty
       run, in screen coordinates. */
    {
        int length = 0;
        if (a11y_uia_text_fetch(range->provider, 0, &length, 0, 0, 0) && a11y_uia_current_lines.count > 0) {
            int from, to, line, count;
            a11y_uia_text_range_clamp(range, length);
            from = a11y_uia_line_of(range->start);
            to = range->end > range->start ? a11y_uia_line_of(range->end - 1) : from;
            count = to - from + 1;
            array = SafeArrayCreateVector(VT_R8, 0, (ULONG)(4 * count));
            if (array == 0) {
                return E_OUTOFMEMORY;
            }
            if (SUCCEEDED(SafeArrayAccessData(array, (void **)&items))) {
                for (line = from; line <= to; ++line) {
                    double left = a11y_uia_current_lines.rects[4 * line];
                    double top = a11y_uia_current_lines.rects[4 * line + 1];
                    a11y_uia_client_to_screen(range->provider, &left, &top);
                    items[4 * (line - from)] = left;
                    items[4 * (line - from) + 1] = top;
                    items[4 * (line - from) + 2] = a11y_uia_current_lines.rects[4 * line + 2];
                    items[4 * (line - from) + 3] = a11y_uia_current_lines.rects[4 * line + 3];
                }
                SafeArrayUnaccessData(array);
            }
            *result = array;
            return S_OK;
        }
    }
    /* Without lines every run lies within the node: its own rectangle stands
       for them. */
    hr = range->provider->fragment_iface != 0
        ? IRawElementProviderFragment_get_BoundingRectangle(
              (IRawElementProviderFragment *)range->provider->fragment_iface, &bounds)
        : E_FAIL;
    array = SafeArrayCreateVector(VT_R8, 0, SUCCEEDED(hr) ? 4 : 0);
    if (array == 0) {
        return E_OUTOFMEMORY;
    }
    if (SUCCEEDED(hr) && SUCCEEDED(SafeArrayAccessData(array, (void **)&items))) {
        items[0] = bounds.left;
        items[1] = bounds.top;
        items[2] = bounds.width;
        items[3] = bounds.height;
        SafeArrayUnaccessData(array);
    }
    *result = array;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_get_enclosing_element(
    ITextRangeProvider *self, IRawElementProviderSimple **result) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = (IRawElementProviderSimple *)range->provider;
    a11y_uia_callback_provider_add_ref(*result);
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_get_text(
    ITextRangeProvider *self, int max_length, BSTR *result) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    WCHAR *text = 0;
    int length = 0, size;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (!a11y_uia_text_fetch(range->provider, &text, &length, 0, 0, 0)) {
        return UIA_E_ELEMENTNOTAVAILABLE;
    }
    a11y_uia_text_range_clamp(range, length);
    size = range->end - range->start;
    if (max_length >= 0 && size > max_length) {
        size = max_length;
    }
    *result = SysAllocStringLen(text + range->start, (UINT)size);
    free(text);
    return *result != 0 ? S_OK : E_OUTOFMEMORY;
}

/* Offset moved Count units on (back, when negative), stopping at either
   end; Moved is how many it went. */
static int a11y_uia_text_step(const WCHAR *text, int length, int offset, enum TextUnit unit,
                              int count, int *moved) {
    *moved = 0;
    if (unit == TextUnit_Format || unit == TextUnit_Page || unit == TextUnit_Document) {
        if (count > 0 && offset < length) {
            *moved = 1;
            return length;
        }
        if (count < 0 && offset > 0) {
            *moved = -1;
            return 0;
        }
        return offset;
    }
    while (count > 0 && offset < length) {
        offset = a11y_uia_text_next(text, length, offset, unit);
        --count;
        ++*moved;
    }
    while (count < 0 && offset > 0) {
        offset = a11y_uia_text_previous(text, length, offset, unit);
        ++count;
        --*moved;
    }
    return offset;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_move(
    ITextRangeProvider *self, enum TextUnit unit, int count, int *result) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    WCHAR *text = 0;
    int length = 0, degenerate, offset, moved = 0;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (!a11y_uia_text_fetch(range->provider, &text, &length, 0, 0, 0)) {
        return UIA_E_ELEMENTNOTAVAILABLE;
    }
    a11y_uia_text_range_clamp(range, length);
    degenerate = range->start == range->end;
    offset = range->start;
    if (!degenerate && !a11y_uia_text_is_boundary(text, length, offset, unit)) {
        offset = a11y_uia_text_previous(text, length, offset, unit);
    }
    if (count != 0) {
        offset = a11y_uia_text_step(text, length, offset, unit, count, &moved);
        /* A whole unit cannot start at the end. */
        if (!degenerate && offset == length && length > 0 && moved > 0) {
            offset = a11y_uia_text_previous(text, length, length, unit);
            --moved;
        }
    }
    range->start = offset;
    range->end = degenerate ? offset
        : (unit == TextUnit_Format || unit == TextUnit_Page || unit == TextUnit_Document)
              ? length : a11y_uia_text_next(text, length, offset, unit);
    *result = moved;
    free(text);
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_move_endpoint_by_unit(
    ITextRangeProvider *self, enum TextPatternRangeEndpoint endpoint, enum TextUnit unit,
    int count, int *result) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    WCHAR *text = 0;
    int length = 0, offset, moved = 0;
    if (result == 0) {
        return E_INVALIDARG;
    }
    *result = 0;
    if (!a11y_uia_text_fetch(range->provider, &text, &length, 0, 0, 0)) {
        return UIA_E_ELEMENTNOTAVAILABLE;
    }
    a11y_uia_text_range_clamp(range, length);
    offset = endpoint == TextPatternRangeEndpoint_Start ? range->start : range->end;
    offset = a11y_uia_text_step(text, length, offset, unit, count, &moved);
    if (endpoint == TextPatternRangeEndpoint_Start) {
        range->start = offset;
        if (range->end < offset) {
            range->end = offset;
        }
    } else {
        range->end = offset;
        if (range->start > offset) {
            range->start = offset;
        }
    }
    *result = moved;
    free(text);
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_move_endpoint_by_range(
    ITextRangeProvider *self, enum TextPatternRangeEndpoint endpoint,
    ITextRangeProvider *other, enum TextPatternRangeEndpoint other_endpoint) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    struct a11y_uia_text_range *target = a11y_uia_text_range_of(other);
    int offset;
    if (target == 0 || target->provider != range->provider) {
        return E_INVALIDARG;
    }
    offset = other_endpoint == TextPatternRangeEndpoint_Start ? target->start : target->end;
    if (endpoint == TextPatternRangeEndpoint_Start) {
        range->start = offset;
        if (range->end < offset) {
            range->end = offset;
        }
    } else {
        range->end = offset;
        if (range->start > offset) {
            range->start = offset;
        }
    }
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_select(ITextRangeProvider *self) {
    struct a11y_uia_text_range *range = (struct a11y_uia_text_range *)self;
    uint64_t frame[6];
    if (a11y_uia_select_text_fn == 0 || range->start < 0 || range->end < range->start) {
        return UIA_E_INVALIDOPERATION;
    }
    frame[0] = range->provider->session;
    frame[1] = range->provider->provider;
    frame[2] = range->provider->object_token;
    frame[3] = 0;
    frame[4] = 0;
    frame[5] = 0;
    return a11y_uia_select_text_fn(frame, (uint32_t)range->start, (uint32_t)range->end,
                                   range->provider->callback_context) == 1
        ? S_OK : UIA_E_ELEMENTNOTAVAILABLE;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_add_to_selection(ITextRangeProvider *self) {
    (void)self;
    return UIA_E_INVALIDOPERATION;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_remove_from_selection(ITextRangeProvider *self) {
    (void)self;
    return UIA_E_INVALIDOPERATION;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_scroll_into_view(
    ITextRangeProvider *self, BOOL align_to_top) {
    (void)self;
    (void)align_to_top;
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE a11y_uia_text_range_get_children(
    ITextRangeProvider *self, SAFEARRAY **result) {
    (void)self;
    if (result == 0) {
        return E_INVALIDARG;
    }
    return a11y_uia_text_array_of(0, result);
}

static const ITextRangeProviderVtbl a11y_uia_text_range_vtbl = {
    a11y_uia_text_range_query_interface,
    a11y_uia_text_range_add_ref,
    a11y_uia_text_range_release,
    a11y_uia_text_range_clone,
    a11y_uia_text_range_compare,
    a11y_uia_text_range_compare_endpoints,
    a11y_uia_text_range_expand_to_enclosing_unit,
    a11y_uia_text_range_find_attribute,
    a11y_uia_text_range_find_text,
    a11y_uia_text_range_get_attribute_value,
    a11y_uia_text_range_get_bounding_rectangles,
    a11y_uia_text_range_get_enclosing_element,
    a11y_uia_text_range_get_text,
    a11y_uia_text_range_move,
    a11y_uia_text_range_move_endpoint_by_unit,
    a11y_uia_text_range_move_endpoint_by_range,
    a11y_uia_text_range_select,
    a11y_uia_text_range_add_to_selection,
    a11y_uia_text_range_remove_from_selection,
    a11y_uia_text_range_scroll_into_view,
    a11y_uia_text_range_get_children
};
#endif

uint32_t a11y_uia_query_interface(a11y_uia_callback callback,
                                  uint64_t session,
                                  uint64_t provider,
                                  uint32_t interface_id,
                                  void *context) {
    if (callback == 0) {
        return 0;
    }
    return callback(session, provider, interface_id, context);
}

uint32_t a11y_uia_add_ref(a11y_uia_callback callback,
                          uint64_t session,
                          uint64_t provider,
                          void *context) {
    if (callback == 0) {
        return 0;
    }
    return callback(session, provider, 0, context);
}

uint32_t a11y_uia_release(a11y_uia_callback callback,
                          uint64_t session,
                          uint64_t provider,
                          void *context) {
    if (callback == 0) {
        return 0;
    }
    return callback(session, provider, 0, context);
}

a11y_uia_hresult a11y_uia_dispatch_provider_method(
    a11y_uia_callback callback,
    uint64_t session,
    uint64_t provider,
    uint32_t method,
    void *context) {
    if (callback == 0) {
        return (a11y_uia_hresult)0x80004005u;
    }
    return (a11y_uia_hresult)callback(session, provider, method, context);
}

a11y_uia_hresult a11y_uia_dispatch_provider_frame(
    a11y_uia_callback callback,
    const uint64_t *frame,
    void *context) {
    if (callback == 0 || frame == 0) {
        return (a11y_uia_hresult)0x80004005u;
    }
    return (a11y_uia_hresult)callback(frame[0], frame[1],
                                      (uint32_t)frame[2], context);
}

a11y_uia_hresult a11y_uia_dispatch_provider_full_frame(
    a11y_uia_frame_callback callback,
    const uint64_t *frame,
    void *context) {
    if (callback == 0 || frame == 0) {
        return (a11y_uia_hresult)0x80004005u;
    }
    return (a11y_uia_hresult)callback(frame, context);
}

void *a11y_uia_copy_bstr(const uint16_t *text, uint64_t units) {
    size_t bytes;
    uint16_t *copy;

    if (text == 0 && units != 0) {
        return 0;
    }
    if (units > ((uint64_t)(SIZE_MAX / sizeof(uint16_t)) - 1u)) {
        return 0;
    }

    bytes = (size_t)(units + 1u) * sizeof(uint16_t);
    copy = (uint16_t *)malloc(bytes);
    if (copy == 0) {
        return 0;
    }
    if (units != 0) {
        memcpy(copy, text, (size_t)units * sizeof(uint16_t));
    }
    copy[units] = 0;
    return copy;
}

void a11y_uia_destroy_bstr(void *text) {
    free(text);
}

void *a11y_uia_copy_uint32_safearray(const uint32_t *items, uint64_t count) {
    uint32_t *copy;

    if (items == 0 && count != 0) {
        return 0;
    }
    if (count > (uint64_t)(SIZE_MAX / sizeof(uint32_t))) {
        return 0;
    }

    copy = (uint32_t *)malloc((size_t)count * sizeof(uint32_t));
    if (copy == 0 && count != 0) {
        return 0;
    }
    if (count != 0) {
        memcpy(copy, items, (size_t)count * sizeof(uint32_t));
    }
    return copy;
}

void a11y_uia_destroy_safearray(void *items) {
    free(items);
}

a11y_uia_hresult a11y_uia_translate_hresult(a11y_uia_hresult status) {
    return status;
}

uint32_t a11y_uia_probe_client_runtime(
    struct a11y_uia_client_runtime_probe *report) {
#if defined(_WIN32)
    HRESULT hr;
    IUIAutomation *automation = 0;
    IUIAutomationElement *root = 0;
    BSTR name = 0;
    uint32_t initialized_here = 0;

    if (report == 0) {
        return 0;
    }
    memset(report, 0, sizeof(*report));

    hr = CoInitializeEx(0, COINIT_APARTMENTTHREADED);
    report->coinitialize_hresult = (int32_t)hr;
    if (SUCCEEDED(hr)) {
        report->coinitialized = 1;
        initialized_here = 1;
    } else if (hr == RPC_E_CHANGED_MODE) {
        report->coinitialized = 1;
    } else {
        return 0;
    }

    hr = CoCreateInstance(&CLSID_CUIAutomation, 0, CLSCTX_INPROC_SERVER,
                          &IID_IUIAutomation, (void **)&automation);
    report->cocreate_hresult = (int32_t)hr;
    if (FAILED(hr) || automation == 0) {
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }
    report->automation_created = 1;

    hr = IUIAutomation_GetRootElement(automation, &root);
    report->get_root_hresult = (int32_t)hr;
    if (SUCCEEDED(hr) && root != 0) {
        report->root_element_obtained = 1;
        hr = IUIAutomationElement_get_CurrentName(root, &name);
        report->get_name_hresult = (int32_t)hr;
        if (SUCCEEDED(hr)) {
            report->root_name_obtained = 1;
        }
        if (name != 0) {
            SysFreeString(name);
        }
        IUIAutomationElement_Release(root);
    }

    IUIAutomation_Release(automation);
    if (initialized_here) {
        CoUninitialize();
    }

    report->client_runtime_available =
        report->coinitialized && report->automation_created
        && report->root_element_obtained;
    return report->client_runtime_available;
#else
    if (report != 0) {
        memset(report, 0, sizeof(*report));
    }
    return 0;
#endif
}

uint32_t a11y_uia_probe_host_window_handshake(
    struct a11y_uia_host_window_probe *report) {
#if defined(_WIN32)
    HINSTANCE instance;
    WNDCLASSEXW wc;
    HWND hwnd;
    LRESULT result;

    if (report == 0) {
        return 0;
    }
    memset(report, 0, sizeof(*report));

    instance = GetModuleHandleW(0);
    memset(&wc, 0, sizeof(wc));
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = a11y_uia_probe_window_proc;
    wc.hInstance = instance;
    wc.lpszClassName = a11y_uia_probe_class_name;

    if (RegisterClassExW(&wc) != 0 || GetLastError() == ERROR_CLASS_ALREADY_EXISTS) {
        report->window_class_registered = 1;
    } else {
        report->register_error = (int32_t)GetLastError();
        return 0;
    }

    hwnd = CreateWindowExW(0, a11y_uia_probe_class_name,
                           L"A11yKit UIA Host Probe",
                           WS_OVERLAPPEDWINDOW,
                           CW_USEDEFAULT, CW_USEDEFAULT, 1, 1,
                           0, 0, instance, 0);
    if (hwnd == 0) {
        report->create_error = (int32_t)GetLastError();
        return 0;
    }
    report->window_created = 1;
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, (LONG_PTR)report);

    result = SendMessageW(hwnd, WM_GETOBJECT, 0, UiaRootObjectId);
    (void)result;

    if (DestroyWindow(hwnd)) {
        report->window_destroyed = 1;
    }

    return report->window_class_registered
        && report->window_created
        && report->wm_getobject_sent
        && report->uia_root_object_id_matched
        && report->return_raw_element_provider_called
        && report->null_provider_returned_zero
        && report->window_destroyed;
#else
    if (report != 0) {
        memset(report, 0, sizeof(*report));
    }
    return 0;
#endif
}

uint32_t a11y_uia_probe_minimal_provider_host_window(
    struct a11y_uia_minimal_provider_host_window_probe *report) {
#if defined(_WIN32)
    HRESULT hr;
    HINSTANCE instance;
    WNDCLASSEXW wc;
    HWND hwnd;
    struct a11y_uia_minimal_provider *provider;
    struct a11y_uia_minimal_provider_window_context context;
    IUIAutomation *automation = 0;
    IUIAutomationElement *element = 0;
    uint32_t initialized_here = 0;

    if (report == 0) {
        return 0;
    }
    memset(report, 0, sizeof(*report));

    hr = CoInitializeEx(0, COINIT_APARTMENTTHREADED);
    report->coinitialize_hresult = (int32_t)hr;
    if (SUCCEEDED(hr)) {
        report->coinitialized = 1;
        initialized_here = 1;
    } else if (hr == RPC_E_CHANGED_MODE) {
        report->coinitialized = 1;
    } else {
        return 0;
    }

    provider = (struct a11y_uia_minimal_provider *)calloc(1, sizeof(*provider));
    if (provider == 0) {
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }
    provider->lpVtbl = &a11y_uia_minimal_provider_vtbl;
    provider->refs = 1;
    provider->report = report;
    report->provider_created = 1;
    report->provider_final_ref_count = 1;

    instance = GetModuleHandleW(0);
    memset(&wc, 0, sizeof(wc));
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = a11y_uia_minimal_provider_probe_window_proc;
    wc.hInstance = instance;
    wc.lpszClassName = a11y_uia_minimal_provider_probe_class_name;

    if (RegisterClassExW(&wc) != 0 || GetLastError() == ERROR_CLASS_ALREADY_EXISTS) {
        report->window_class_registered = 1;
    } else {
        report->register_error = (int32_t)GetLastError();
        IRawElementProviderSimple_Release((IRawElementProviderSimple *)provider);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }

    hwnd = CreateWindowExW(0, a11y_uia_minimal_provider_probe_class_name,
                           L"A11yKit UIA Minimal Provider Probe",
                           WS_OVERLAPPEDWINDOW,
                           CW_USEDEFAULT, CW_USEDEFAULT, 1, 1,
                           0, 0, instance, 0);
    if (hwnd == 0) {
        report->create_error = (int32_t)GetLastError();
        IRawElementProviderSimple_Release((IRawElementProviderSimple *)provider);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }
    report->window_created = 1;
    provider->host_hwnd = hwnd;
    context.report = report;
    context.provider = (IRawElementProviderSimple *)provider;
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, (LONG_PTR)&context);

    (void)SendMessageW(hwnd, WM_GETOBJECT, 0, UiaRootObjectId);

    hr = CoCreateInstance(&CLSID_CUIAutomation, 0, CLSCTX_INPROC_SERVER,
                          &IID_IUIAutomation, (void **)&automation);
    report->cocreate_hresult = (int32_t)hr;
    if (SUCCEEDED(hr) && automation != 0) {
        report->element_from_handle_called = 1;
        hr = IUIAutomation_ElementFromHandle(automation, hwnd, &element);
        report->element_from_handle_hresult = (int32_t)hr;
        if (SUCCEEDED(hr) && element != 0) {
            report->element_from_handle_succeeded = 1;
            IUIAutomationElement_Release(element);
        }
        IUIAutomation_Release(automation);
    }

    SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
    if (DestroyWindow(hwnd)) {
        report->window_destroyed = 1;
    }

    IRawElementProviderSimple_Release((IRawElementProviderSimple *)provider);

    if (initialized_here) {
        CoUninitialize();
    }

    return report->coinitialized
        && report->window_class_registered
        && report->window_created
        && report->provider_created
        && report->wm_getobject_sent
        && report->uia_root_object_id_matched
        && report->return_raw_element_provider_called
        && report->provider_release_called
        && report->window_destroyed;
#else
    if (report != 0) {
        memset(report, 0, sizeof(*report));
    }
    return 0;
#endif
}

uint32_t a11y_uia_probe_callback_provider_host_window(
    uint64_t session,
    uint64_t provider_id,
    uint64_t object_token,
    uint32_t provider_options_method,
    uint32_t pattern_provider_method,
    uint32_t property_value_method,
    uint32_t host_raw_element_provider_method,
    uint32_t fragment_navigate_method,
    uint32_t fragment_runtime_id_method,
    uint32_t fragment_bounding_rectangle_method,
    uint32_t fragment_embedded_roots_method,
    uint32_t fragment_set_focus_method,
    uint32_t fragment_root_method,
    uint32_t root_from_point_method,
    uint32_t root_get_focus_method,
    uint32_t invoke_provider_invoke_method,
    uint32_t toggle_provider_toggle_method,
    uint32_t expand_collapse_provider_expand_method,
    uint32_t expand_collapse_provider_collapse_method,
    uint32_t scroll_item_provider_scroll_into_view_method,
    uint32_t selection_item_provider_select_method,
    uint32_t selection_item_provider_add_to_selection_method,
    uint32_t selection_item_provider_remove_from_selection_method,
    uint32_t selection_item_provider_get_is_selected_method,
    uint32_t selection_item_provider_get_selection_container_method,
    uint32_t range_value_provider_set_value_method,
    uint32_t range_value_provider_get_value_method,
    uint32_t range_value_provider_get_is_read_only_method,
    uint32_t range_value_provider_get_maximum_method,
    uint32_t range_value_provider_get_minimum_method,
    uint32_t range_value_provider_get_large_change_method,
    uint32_t range_value_provider_get_small_change_method,
    uint32_t window_provider_close_method,
    uint32_t window_provider_get_can_maximize_method,
    uint32_t window_provider_get_can_minimize_method,
    uint32_t window_provider_get_is_modal_method,
    uint32_t window_provider_get_visual_state_method,
    uint32_t window_provider_get_interaction_state_method,
    uint32_t advise_events_advise_method,
    uint32_t advise_events_unadvise_method,
    a11y_uia_callback callback,
    a11y_uia_frame_callback frame_callback,
    a11y_uia_value_callback value_callback,
    a11y_uia_uint32_array_callback uint32_array_callback,
    a11y_uia_rectangle_callback rectangle_callback,
    a11y_uia_boolean_callback boolean_callback,
    a11y_uia_pattern_callback pattern_callback,
    a11y_uia_state_callback state_callback,
    a11y_uia_range_value_callback range_value_callback,
    a11y_uia_range_value_query_callback range_value_query_callback,
    a11y_uia_window_query_callback window_query_callback,
    void *callback_context,
    struct a11y_uia_callback_provider_host_window_probe *report) {
#if defined(_WIN32)
    HRESULT hr;
    HINSTANCE instance;
    WNDCLASSEXW wc;
    HWND hwnd;
    struct a11y_uia_callback_provider *provider;
    struct a11y_uia_callback_provider_window_context context;
    enum ProviderOptions options;
    VARIANT property_value;
    IUnknown *pattern_provider = 0;
    IInvokeProvider *invoke_provider = 0;
    IToggleProvider *toggle_provider = 0;
    enum ToggleState toggle_state = ToggleState_Off;
    IExpandCollapseProvider *expand_collapse_provider = 0;
    enum ExpandCollapseState expand_collapse_state =
        ExpandCollapseState_Collapsed;
    IScrollItemProvider *scroll_item_provider = 0;
    ISelectionItemProvider *selection_item_provider = 0;
    IRawElementProviderSimple *selection_container = 0;
    BOOL selection_item_selected = FALSE;
    IRangeValueProvider *range_value_provider = 0;
    double range_value_numeric = 0.0;
    BOOL range_value_bool = FALSE;
    IWindowProvider *window_provider = 0;
    BOOL window_bool = FALSE;
    enum WindowVisualState window_visual_state = WindowVisualState_Normal;
    enum WindowInteractionState window_interaction_state =
        WindowInteractionState_Running;
    IRawElementProviderAdviseEvents *advise_events_provider = 0;
    IRawElementProviderSimple *host_provider = 0;
    IRawElementProviderFragment *fragment = 0;
    IRawElementProviderFragment *fragment_result = 0;
    IRawElementProviderFragmentRoot *fragment_root = 0;
    SAFEARRAY *fragment_array = 0;
    struct UiaRect rectangle;
    uint32_t initialized_here = 0;

    if (report == 0) {
        return 0;
    }
    memset(report, 0, sizeof(*report));

    if ((callback == 0 && frame_callback == 0) || session == 0 || provider_id == 0
        || object_token == 0
        || provider_options_method == 0 || pattern_provider_method == 0
        || property_value_method == 0 || host_raw_element_provider_method == 0
        || fragment_navigate_method == 0 || fragment_runtime_id_method == 0
        || fragment_bounding_rectangle_method == 0
        || fragment_embedded_roots_method == 0 || fragment_set_focus_method == 0
        || fragment_root_method == 0 || root_from_point_method == 0
        || root_get_focus_method == 0
        || invoke_provider_invoke_method == 0
        || toggle_provider_toggle_method == 0
        || expand_collapse_provider_expand_method == 0
        || expand_collapse_provider_collapse_method == 0
        || scroll_item_provider_scroll_into_view_method == 0
        || selection_item_provider_select_method == 0
        || selection_item_provider_add_to_selection_method == 0
        || selection_item_provider_remove_from_selection_method == 0
        || selection_item_provider_get_is_selected_method == 0
        || selection_item_provider_get_selection_container_method == 0
        || range_value_provider_set_value_method == 0
        || range_value_provider_get_value_method == 0
        || range_value_provider_get_is_read_only_method == 0
        || range_value_provider_get_maximum_method == 0
        || range_value_provider_get_minimum_method == 0
        || range_value_provider_get_large_change_method == 0
        || range_value_provider_get_small_change_method == 0
        || window_provider_close_method == 0
        || window_provider_get_can_maximize_method == 0
        || window_provider_get_can_minimize_method == 0
        || window_provider_get_is_modal_method == 0
        || window_provider_get_visual_state_method == 0
        || window_provider_get_interaction_state_method == 0
        || advise_events_advise_method == 0
        || advise_events_unadvise_method == 0
        || range_value_callback == 0
        || range_value_query_callback == 0
        || window_query_callback == 0) {
        return 0;
    }

    hr = CoInitializeEx(0, COINIT_APARTMENTTHREADED);
    report->coinitialize_hresult = (int32_t)hr;
    if (SUCCEEDED(hr)) {
        report->coinitialized = 1;
        initialized_here = 1;
    } else if (hr == RPC_E_CHANGED_MODE) {
        report->coinitialized = 1;
    } else {
        return 0;
    }

    provider =
        (struct a11y_uia_callback_provider *)calloc(1, sizeof(*provider));
    if (provider == 0) {
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }
    provider->fragment_iface =
        (struct a11y_uia_callback_provider_fragment_iface *)
            calloc(1, sizeof(*provider->fragment_iface));
    provider->fragment_root_iface =
        (struct a11y_uia_callback_provider_fragment_root_iface *)
            calloc(1, sizeof(*provider->fragment_root_iface));
    provider->invoke_iface =
        (struct a11y_uia_callback_provider_invoke_iface *)
            calloc(1, sizeof(*provider->invoke_iface));
    provider->toggle_iface =
        (struct a11y_uia_callback_provider_toggle_iface *)
            calloc(1, sizeof(*provider->toggle_iface));
    provider->expand_collapse_iface =
        (struct a11y_uia_callback_provider_expand_collapse_iface *)
            calloc(1, sizeof(*provider->expand_collapse_iface));
    provider->scroll_item_iface =
        (struct a11y_uia_callback_provider_scroll_item_iface *)
            calloc(1, sizeof(*provider->scroll_item_iface));
    provider->selection_item_iface =
        (struct a11y_uia_callback_provider_selection_item_iface *)
            calloc(1, sizeof(*provider->selection_item_iface));
    provider->range_value_iface =
        (struct a11y_uia_callback_provider_range_value_iface *)
            calloc(1, sizeof(*provider->range_value_iface));
    provider->window_iface =
        (struct a11y_uia_callback_provider_window_iface *)
            calloc(1, sizeof(*provider->window_iface));
    provider->advise_events_iface =
        (struct a11y_uia_callback_provider_advise_events_iface *)
            calloc(1, sizeof(*provider->advise_events_iface));
    if (provider->fragment_iface == 0 || provider->fragment_root_iface == 0
        || provider->invoke_iface == 0 || provider->toggle_iface == 0
        || provider->expand_collapse_iface == 0
        || provider->scroll_item_iface == 0
        || provider->selection_item_iface == 0
        || provider->range_value_iface == 0
        || provider->window_iface == 0
        || provider->advise_events_iface == 0) {
        free(provider->fragment_iface);
        free(provider->fragment_root_iface);
        free(provider->invoke_iface);
        free(provider->toggle_iface);
        free(provider->expand_collapse_iface);
        free(provider->scroll_item_iface);
        free(provider->selection_item_iface);
        free(provider->range_value_iface);
        free(provider->window_iface);
        free(provider->advise_events_iface);
        free(provider);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }
    provider->lpVtbl = &a11y_uia_callback_provider_vtbl;
    provider->fragment_iface->lpVtbl = &a11y_uia_callback_fragment_vtbl;
    provider->fragment_iface->owner = provider;
    provider->fragment_root_iface->lpVtbl =
        &a11y_uia_callback_fragment_root_vtbl;
    provider->fragment_root_iface->owner = provider;
    provider->invoke_iface->lpVtbl = &a11y_uia_callback_invoke_vtbl;
    provider->invoke_iface->owner = provider;
    provider->toggle_iface->lpVtbl = &a11y_uia_callback_toggle_vtbl;
    provider->toggle_iface->owner = provider;
    provider->expand_collapse_iface->lpVtbl =
        &a11y_uia_callback_expand_collapse_vtbl;
    provider->expand_collapse_iface->owner = provider;
    provider->scroll_item_iface->lpVtbl =
        &a11y_uia_callback_scroll_item_vtbl;
    provider->scroll_item_iface->owner = provider;
    provider->selection_item_iface->lpVtbl =
        &a11y_uia_callback_selection_item_vtbl;
    provider->selection_item_iface->owner = provider;
    provider->range_value_iface->lpVtbl =
        &a11y_uia_callback_range_value_vtbl;
    provider->range_value_iface->owner = provider;
    provider->window_iface->lpVtbl = &a11y_uia_callback_window_vtbl;
    provider->window_iface->owner = provider;
    provider->advise_events_iface->lpVtbl =
        &a11y_uia_callback_advise_events_vtbl;
    provider->advise_events_iface->owner = provider;
    provider->refs = 1;
    provider->session = session;
    provider->provider = provider_id;
    provider->object_token = object_token;
    provider->provider_options_method = provider_options_method;
    provider->pattern_provider_method = pattern_provider_method;
    provider->property_value_method = property_value_method;
    provider->host_raw_element_provider_method = host_raw_element_provider_method;
    provider->fragment_navigate_method = fragment_navigate_method;
    provider->fragment_runtime_id_method = fragment_runtime_id_method;
    provider->fragment_bounding_rectangle_method =
        fragment_bounding_rectangle_method;
    provider->fragment_embedded_roots_method = fragment_embedded_roots_method;
    provider->fragment_set_focus_method = fragment_set_focus_method;
    provider->fragment_root_method = fragment_root_method;
    provider->root_from_point_method = root_from_point_method;
    provider->root_get_focus_method = root_get_focus_method;
    provider->invoke_provider_invoke_method = invoke_provider_invoke_method;
    provider->toggle_provider_toggle_method = toggle_provider_toggle_method;
    provider->expand_collapse_provider_expand_method =
        expand_collapse_provider_expand_method;
    provider->expand_collapse_provider_collapse_method =
        expand_collapse_provider_collapse_method;
    provider->scroll_item_provider_scroll_into_view_method =
        scroll_item_provider_scroll_into_view_method;
    provider->selection_item_provider_select_method =
        selection_item_provider_select_method;
    provider->selection_item_provider_add_to_selection_method =
        selection_item_provider_add_to_selection_method;
    provider->selection_item_provider_remove_from_selection_method =
        selection_item_provider_remove_from_selection_method;
    provider->selection_item_provider_get_is_selected_method =
        selection_item_provider_get_is_selected_method;
    provider->selection_item_provider_get_selection_container_method =
        selection_item_provider_get_selection_container_method;
    provider->range_value_provider_set_value_method =
        range_value_provider_set_value_method;
    provider->range_value_provider_get_value_method =
        range_value_provider_get_value_method;
    provider->range_value_provider_get_is_read_only_method =
        range_value_provider_get_is_read_only_method;
    provider->range_value_provider_get_maximum_method =
        range_value_provider_get_maximum_method;
    provider->range_value_provider_get_minimum_method =
        range_value_provider_get_minimum_method;
    provider->range_value_provider_get_large_change_method =
        range_value_provider_get_large_change_method;
    provider->range_value_provider_get_small_change_method =
        range_value_provider_get_small_change_method;
    provider->window_provider_close_method = window_provider_close_method;
    provider->window_provider_get_can_maximize_method =
        window_provider_get_can_maximize_method;
    provider->window_provider_get_can_minimize_method =
        window_provider_get_can_minimize_method;
    provider->window_provider_get_is_modal_method =
        window_provider_get_is_modal_method;
    provider->window_provider_get_visual_state_method =
        window_provider_get_visual_state_method;
    provider->window_provider_get_interaction_state_method =
        window_provider_get_interaction_state_method;
    provider->advise_events_advise_method = advise_events_advise_method;
    provider->advise_events_unadvise_method = advise_events_unadvise_method;
    provider->callback = callback;
    provider->frame_callback = frame_callback;
    provider->value_callback = value_callback;
    provider->uint32_array_callback = uint32_array_callback;
    provider->rectangle_callback = rectangle_callback;
    provider->boolean_callback = boolean_callback;
    provider->pattern_callback = pattern_callback;
    provider->state_callback = state_callback;
    provider->range_value_callback = range_value_callback;
    provider->range_value_query_callback = range_value_query_callback;
    provider->window_query_callback = window_query_callback;
    provider->callback_context = callback_context;
    provider->report = report;
    report->provider_created = 1;
    report->provider_final_ref_count = 1;

    instance = GetModuleHandleW(0);
    memset(&wc, 0, sizeof(wc));
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = a11y_uia_callback_provider_probe_window_proc;
    wc.hInstance = instance;
    wc.lpszClassName = a11y_uia_callback_provider_probe_class_name;

    if (RegisterClassExW(&wc) != 0 || GetLastError() == ERROR_CLASS_ALREADY_EXISTS) {
        report->window_class_registered = 1;
    } else {
        report->register_error = (int32_t)GetLastError();
        IRawElementProviderSimple_Release((IRawElementProviderSimple *)provider);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }

    hwnd = CreateWindowExW(0, a11y_uia_callback_provider_probe_class_name,
                           L"A11yKit UIA Callback Provider Probe",
                           WS_OVERLAPPEDWINDOW,
                           CW_USEDEFAULT, CW_USEDEFAULT, 1, 1,
                           0, 0, instance, 0);
    if (hwnd == 0) {
        report->create_error = (int32_t)GetLastError();
        IRawElementProviderSimple_Release((IRawElementProviderSimple *)provider);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }
    report->window_created = 1;
    context.report = report;
    context.provider = (IRawElementProviderSimple *)provider;
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, (LONG_PTR)&context);

    (void)SendMessageW(hwnd, WM_GETOBJECT, 0, UiaRootObjectId);

    hr = IRawElementProviderSimple_get_ProviderOptions
        ((IRawElementProviderSimple *)provider, &options);
    (void)options;
    report->provider_options_hresult = (int32_t)hr;

    hr = IRawElementProviderSimple_GetPatternProvider
        ((IRawElementProviderSimple *)provider, UIA_InvokePatternId,
         &pattern_provider);
    report->pattern_provider_hresult = (int32_t)hr;
    if (pattern_provider != 0) {
        hr = IUnknown_QueryInterface(pattern_provider, &IID_IInvokeProvider,
                                     (void **)&invoke_provider);
        if (SUCCEEDED(hr) && invoke_provider != 0) {
            hr = IInvokeProvider_Invoke(invoke_provider);
            report->invoke_provider_invoke_hresult = (int32_t)hr;
            IInvokeProvider_Release(invoke_provider);
            invoke_provider = 0;
        } else {
            report->invoke_provider_invoke_hresult = (int32_t)hr;
        }
        IUnknown_Release(pattern_provider);
        pattern_provider = 0;
    }

    hr = IRawElementProviderSimple_GetPatternProvider
        ((IRawElementProviderSimple *)provider, UIA_TogglePatternId,
         &pattern_provider);
    if (pattern_provider != 0) {
        hr = IUnknown_QueryInterface(pattern_provider, &IID_IToggleProvider,
                                     (void **)&toggle_provider);
        if (SUCCEEDED(hr) && toggle_provider != 0) {
            hr = IToggleProvider_Toggle(toggle_provider);
            report->toggle_provider_toggle_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IToggleProvider_get_ToggleState(toggle_provider,
                                                     &toggle_state);
            }
            report->toggle_provider_get_state_hresult = (int32_t)hr;
            IToggleProvider_Release(toggle_provider);
            toggle_provider = 0;
        } else {
            report->toggle_provider_toggle_hresult = (int32_t)hr;
            report->toggle_provider_get_state_hresult = (int32_t)hr;
        }
        IUnknown_Release(pattern_provider);
        pattern_provider = 0;
    }

    hr = IRawElementProviderSimple_GetPatternProvider
        ((IRawElementProviderSimple *)provider, UIA_ExpandCollapsePatternId,
         &pattern_provider);
    if (pattern_provider != 0) {
        hr = IUnknown_QueryInterface(pattern_provider,
                                     &IID_IExpandCollapseProvider,
                                     (void **)&expand_collapse_provider);
        if (SUCCEEDED(hr) && expand_collapse_provider != 0) {
            hr = IExpandCollapseProvider_Expand(expand_collapse_provider);
            report->expand_collapse_provider_expand_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IExpandCollapseProvider_Collapse
                    (expand_collapse_provider);
            }
            report->expand_collapse_provider_collapse_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IExpandCollapseProvider_get_ExpandCollapseState
                    (expand_collapse_provider, &expand_collapse_state);
            }
            report->expand_collapse_provider_get_state_hresult =
                (int32_t)hr;
            IExpandCollapseProvider_Release(expand_collapse_provider);
            expand_collapse_provider = 0;
        } else {
            report->expand_collapse_provider_expand_hresult = (int32_t)hr;
            report->expand_collapse_provider_collapse_hresult = (int32_t)hr;
            report->expand_collapse_provider_get_state_hresult = (int32_t)hr;
        }
        IUnknown_Release(pattern_provider);
        pattern_provider = 0;
    }

    hr = IRawElementProviderSimple_QueryInterface(
        (IRawElementProviderSimple *)provider,
        &IID_IRawElementProviderAdviseEvents,
        (void **)&advise_events_provider);
    if (SUCCEEDED(hr) && advise_events_provider != 0) {
        hr = IRawElementProviderAdviseEvents_AdviseEventAdded
            (advise_events_provider, UIA_AutomationFocusChangedEventId, 0);
        report->advise_events_advise_hresult = (int32_t)hr;
        if (SUCCEEDED(hr)) {
            hr = IRawElementProviderAdviseEvents_AdviseEventRemoved
                (advise_events_provider, UIA_AutomationFocusChangedEventId, 0);
        }
        report->advise_events_unadvise_hresult = (int32_t)hr;
        IRawElementProviderAdviseEvents_Release(advise_events_provider);
        advise_events_provider = 0;
    } else {
        report->advise_events_advise_hresult = (int32_t)hr;
        report->advise_events_unadvise_hresult = (int32_t)hr;
    }

    hr = IRawElementProviderSimple_GetPatternProvider
        ((IRawElementProviderSimple *)provider, UIA_ScrollItemPatternId,
         &pattern_provider);
    if (pattern_provider != 0) {
        hr = IUnknown_QueryInterface(pattern_provider,
                                     &IID_IScrollItemProvider,
                                     (void **)&scroll_item_provider);
        if (SUCCEEDED(hr) && scroll_item_provider != 0) {
            hr = IScrollItemProvider_ScrollIntoView(scroll_item_provider);
            report->scroll_item_provider_scroll_into_view_hresult =
                (int32_t)hr;
            IScrollItemProvider_Release(scroll_item_provider);
            scroll_item_provider = 0;
        } else {
            report->scroll_item_provider_scroll_into_view_hresult =
                (int32_t)hr;
        }
        IUnknown_Release(pattern_provider);
        pattern_provider = 0;
    }

    hr = IRawElementProviderSimple_GetPatternProvider
        ((IRawElementProviderSimple *)provider, UIA_SelectionItemPatternId,
         &pattern_provider);
    if (pattern_provider != 0) {
        hr = IUnknown_QueryInterface(pattern_provider,
                                     &IID_ISelectionItemProvider,
                                     (void **)&selection_item_provider);
        if (SUCCEEDED(hr) && selection_item_provider != 0) {
            hr = ISelectionItemProvider_Select(selection_item_provider);
            report->selection_item_provider_select_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = ISelectionItemProvider_AddToSelection
                    (selection_item_provider);
            }
            report->selection_item_provider_add_to_selection_hresult =
                (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = ISelectionItemProvider_RemoveFromSelection
                    (selection_item_provider);
            }
            report->selection_item_provider_remove_from_selection_hresult =
                (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = ISelectionItemProvider_get_IsSelected
                    (selection_item_provider, &selection_item_selected);
            }
            report->selection_item_provider_get_is_selected_hresult =
                (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = ISelectionItemProvider_get_SelectionContainer
                    (selection_item_provider, &selection_container);
            }
            report->selection_item_provider_get_selection_container_hresult =
                (int32_t)hr;
            if (selection_container != 0) {
                IRawElementProviderSimple_Release(selection_container);
                selection_container = 0;
            }
            ISelectionItemProvider_Release(selection_item_provider);
            selection_item_provider = 0;
        } else {
            report->selection_item_provider_select_hresult = (int32_t)hr;
            report->selection_item_provider_add_to_selection_hresult =
                (int32_t)hr;
            report->selection_item_provider_remove_from_selection_hresult =
                (int32_t)hr;
            report->selection_item_provider_get_is_selected_hresult =
                (int32_t)hr;
            report->selection_item_provider_get_selection_container_hresult =
                (int32_t)hr;
        }
        IUnknown_Release(pattern_provider);
        pattern_provider = 0;
    }

    hr = IRawElementProviderSimple_GetPatternProvider
        ((IRawElementProviderSimple *)provider, UIA_WindowPatternId,
         &pattern_provider);
    if (pattern_provider != 0) {
        hr = IUnknown_QueryInterface(pattern_provider, &IID_IWindowProvider,
                                     (void **)&window_provider);
        if (SUCCEEDED(hr) && window_provider != 0) {
            hr = IWindowProvider_Close(window_provider);
            report->window_provider_close_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IWindowProvider_get_CanMaximize
                    (window_provider, &window_bool);
            }
            report->window_provider_get_can_maximize_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IWindowProvider_get_CanMinimize
                    (window_provider, &window_bool);
            }
            report->window_provider_get_can_minimize_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IWindowProvider_get_IsModal
                    (window_provider, &window_bool);
            }
            report->window_provider_get_is_modal_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IWindowProvider_get_WindowVisualState
                    (window_provider, &window_visual_state);
            }
            report->window_provider_get_visual_state_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IWindowProvider_get_WindowInteractionState
                    (window_provider, &window_interaction_state);
            }
            report->window_provider_get_interaction_state_hresult =
                (int32_t)hr;
            IWindowProvider_Release(window_provider);
            window_provider = 0;
        } else {
            report->window_provider_close_hresult = (int32_t)hr;
            report->window_provider_get_can_maximize_hresult = (int32_t)hr;
            report->window_provider_get_can_minimize_hresult = (int32_t)hr;
            report->window_provider_get_is_modal_hresult = (int32_t)hr;
            report->window_provider_get_visual_state_hresult = (int32_t)hr;
            report->window_provider_get_interaction_state_hresult =
                (int32_t)hr;
        }
        IUnknown_Release(pattern_provider);
        pattern_provider = 0;
    }

    hr = IRawElementProviderSimple_GetPatternProvider
        ((IRawElementProviderSimple *)provider, UIA_RangeValuePatternId,
         &pattern_provider);
    if (pattern_provider != 0) {
        hr = IUnknown_QueryInterface(pattern_provider,
                                     &IID_IRangeValueProvider,
                                     (void **)&range_value_provider);
        if (SUCCEEDED(hr) && range_value_provider != 0) {
            hr = IRangeValueProvider_SetValue(range_value_provider, 6.0);
            report->range_value_provider_set_value_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IRangeValueProvider_get_Value
                    (range_value_provider, &range_value_numeric);
            }
            report->range_value_provider_get_value_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IRangeValueProvider_get_IsReadOnly
                    (range_value_provider, &range_value_bool);
            }
            report->range_value_provider_get_is_read_only_hresult =
                (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IRangeValueProvider_get_Maximum
                    (range_value_provider, &range_value_numeric);
            }
            report->range_value_provider_get_maximum_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IRangeValueProvider_get_Minimum
                    (range_value_provider, &range_value_numeric);
            }
            report->range_value_provider_get_minimum_hresult = (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IRangeValueProvider_get_LargeChange
                    (range_value_provider, &range_value_numeric);
            }
            report->range_value_provider_get_large_change_hresult =
                (int32_t)hr;
            if (SUCCEEDED(hr)) {
                hr = IRangeValueProvider_get_SmallChange
                    (range_value_provider, &range_value_numeric);
            }
            report->range_value_provider_get_small_change_hresult =
                (int32_t)hr;
            IRangeValueProvider_Release(range_value_provider);
            range_value_provider = 0;
        } else {
            report->range_value_provider_set_value_hresult = (int32_t)hr;
        }
        IUnknown_Release(pattern_provider);
        pattern_provider = 0;
    }

    VariantInit(&property_value);
    hr = IRawElementProviderSimple_GetPropertyValue
        ((IRawElementProviderSimple *)provider, 30005, &property_value);
    report->property_value_hresult = (int32_t)hr;
    VariantClear(&property_value);

    hr = IRawElementProviderSimple_get_HostRawElementProvider
        ((IRawElementProviderSimple *)provider, &host_provider);
    report->host_raw_element_provider_hresult = (int32_t)hr;
    if (host_provider != 0) {
        IRawElementProviderSimple_Release(host_provider);
    }

    hr = IRawElementProviderSimple_QueryInterface(
        (IRawElementProviderSimple *)provider,
        &IID_IRawElementProviderFragment,
        (void **)&fragment);
    if (SUCCEEDED(hr) && fragment != 0) {
        hr = IRawElementProviderFragment_Navigate
            (fragment, NavigateDirection_FirstChild, &fragment_result);
        report->fragment_navigate_hresult = (int32_t)hr;
        if (fragment_result != 0) {
            IRawElementProviderFragment_Release(fragment_result);
            fragment_result = 0;
        }

        hr = IRawElementProviderFragment_GetRuntimeId
            (fragment, &fragment_array);
        report->fragment_runtime_id_hresult = (int32_t)hr;
        if (fragment_array != 0) {
            SafeArrayDestroy(fragment_array);
            fragment_array = 0;
        }

        hr = IRawElementProviderFragment_get_BoundingRectangle
            (fragment, &rectangle);
        report->fragment_bounding_rectangle_hresult = (int32_t)hr;

        hr = IRawElementProviderFragment_GetEmbeddedFragmentRoots
            (fragment, &fragment_array);
        report->fragment_embedded_roots_hresult = (int32_t)hr;
        if (fragment_array != 0) {
            SafeArrayDestroy(fragment_array);
            fragment_array = 0;
        }

        hr = IRawElementProviderFragment_SetFocus(fragment);
        report->fragment_set_focus_hresult = (int32_t)hr;

        hr = IRawElementProviderFragment_get_FragmentRoot
            (fragment, &fragment_root);
        report->fragment_root_hresult = (int32_t)hr;
        if (SUCCEEDED(hr) && fragment_root != 0) {
            hr = IRawElementProviderFragmentRoot_ElementProviderFromPoint
                (fragment_root, 1.0, 2.0, &fragment_result);
            report->root_from_point_hresult = (int32_t)hr;
            if (fragment_result != 0) {
                report->root_from_point_returned_fragment = 1;
                IRawElementProviderFragment_Release(fragment_result);
                fragment_result = 0;
            }

            hr = IRawElementProviderFragmentRoot_GetFocus
                (fragment_root, &fragment_result);
            report->root_get_focus_hresult = (int32_t)hr;
            if (fragment_result != 0) {
                report->root_get_focus_returned_fragment = 1;
                IRawElementProviderFragment_Release(fragment_result);
                fragment_result = 0;
            }
            IRawElementProviderFragmentRoot_Release(fragment_root);
            fragment_root = 0;
        }
        IRawElementProviderFragment_Release(fragment);
        fragment = 0;
    }

    SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
    if (DestroyWindow(hwnd)) {
        report->window_destroyed = 1;
    }

    IRawElementProviderSimple_Release((IRawElementProviderSimple *)provider);

    if (initialized_here) {
        CoUninitialize();
    }

    return report->coinitialized
        && report->window_class_registered
        && report->window_created
        && report->provider_created
        && report->wm_getobject_sent
        && report->uia_root_object_id_matched
        && report->return_raw_element_provider_called
        && report->provider_options_called
        && report->provider_options_callback_called
        && report->provider_options_callback_succeeded
        && report->options_callback_session == session
        && report->options_callback_provider == provider_id
        && report->options_callback_method == provider_options_method
        && report->pattern_provider_called
        && report->pattern_provider_callback_called
        && report->pattern_provider_callback_succeeded
        && report->pattern_provider_returned_invoke
        && report->invoke_provider_invoke_called
        && report->invoke_provider_invoke_callback_called
        && report->invoke_provider_invoke_callback_succeeded
        && report->invoke_provider_invoke_callback_method ==
            invoke_provider_invoke_method
        && report->pattern_provider_returned_toggle
        && report->toggle_provider_toggle_called
        && report->toggle_provider_toggle_callback_called
        && report->toggle_provider_toggle_callback_succeeded
        && report->toggle_provider_toggle_callback_method ==
            toggle_provider_toggle_method
        && report->pattern_provider_returned_expand_collapse
        && report->expand_collapse_provider_expand_called
        && report->expand_collapse_provider_expand_callback_called
        && report->expand_collapse_provider_expand_callback_succeeded
        && report->expand_collapse_provider_expand_callback_method ==
            expand_collapse_provider_expand_method
        && report->expand_collapse_provider_collapse_called
        && report->expand_collapse_provider_collapse_callback_called
        && report->expand_collapse_provider_collapse_callback_succeeded
        && report->expand_collapse_provider_collapse_callback_method ==
            expand_collapse_provider_collapse_method
        && report->pattern_provider_returned_scroll_item
        && report->scroll_item_provider_scroll_into_view_called
        && report->scroll_item_provider_scroll_into_view_callback_called
        && report->scroll_item_provider_scroll_into_view_callback_succeeded
        && report->scroll_item_provider_scroll_into_view_callback_method ==
            scroll_item_provider_scroll_into_view_method
        && report->pattern_provider_returned_window
        && report->window_provider_close_called
        && report->window_provider_close_callback_called
        && report->window_provider_close_callback_succeeded
        && report->window_provider_close_callback_method ==
            window_provider_close_method
        && report->window_provider_get_can_maximize_callback_succeeded
        && report->window_provider_get_can_maximize_callback_method ==
            window_provider_get_can_maximize_method
        && report->window_provider_get_can_minimize_callback_succeeded
        && report->window_provider_get_can_minimize_callback_method ==
            window_provider_get_can_minimize_method
        && report->window_provider_get_is_modal_callback_succeeded
        && report->window_provider_get_is_modal_callback_method ==
            window_provider_get_is_modal_method
        && report->window_provider_get_visual_state_callback_succeeded
        && report->window_provider_get_visual_state_callback_method ==
            window_provider_get_visual_state_method
        && report->window_provider_get_interaction_state_callback_succeeded
        && report->window_provider_get_interaction_state_callback_method ==
            window_provider_get_interaction_state_method
        && report->pattern_provider_returned_range_value
        && report->range_value_provider_set_value_called
        && report->range_value_provider_set_value_callback_called
        && report->range_value_provider_set_value_callback_succeeded
        && report->range_value_provider_set_value_callback_method ==
            range_value_provider_set_value_method
        && report->range_value_provider_get_value_callback_succeeded
        && report->range_value_provider_get_value_callback_method ==
            range_value_provider_get_value_method
        && report->range_value_provider_get_is_read_only_callback_succeeded
        && report->range_value_provider_get_is_read_only_callback_method ==
            range_value_provider_get_is_read_only_method
        && report->range_value_provider_get_maximum_callback_succeeded
        && report->range_value_provider_get_maximum_callback_method ==
            range_value_provider_get_maximum_method
        && report->range_value_provider_get_minimum_callback_succeeded
        && report->range_value_provider_get_minimum_callback_method ==
            range_value_provider_get_minimum_method
        && report->range_value_provider_get_large_change_callback_succeeded
        && report->range_value_provider_get_large_change_callback_method ==
            range_value_provider_get_large_change_method
        && report->range_value_provider_get_small_change_callback_succeeded
        && report->range_value_provider_get_small_change_callback_method ==
            range_value_provider_get_small_change_method
        && report->advise_events_advise_called
        && report->advise_events_advise_callback_called
        && report->advise_events_advise_callback_succeeded
        && report->advise_events_advise_callback_method ==
            advise_events_advise_method
        && report->advise_events_unadvise_called
        && report->advise_events_unadvise_callback_called
        && report->advise_events_unadvise_callback_succeeded
        && report->advise_events_unadvise_callback_method ==
            advise_events_unadvise_method
        && report->pattern_callback_session == session
        && report->pattern_callback_provider == provider_id
        && report->pattern_callback_method == pattern_provider_method
        && report->property_value_called
        && report->property_value_callback_called
        && report->property_value_callback_succeeded
        && report->property_callback_session == session
        && report->property_callback_provider == provider_id
        && report->property_callback_method == property_value_method
        && report->host_raw_element_provider_called
        && report->host_raw_element_provider_callback_called
        && report->host_raw_element_provider_callback_succeeded
        && report->host_raw_element_provider_returned_host
        && report->host_callback_session == session
        && report->host_callback_provider == provider_id
        && report->host_callback_method == host_raw_element_provider_method
        && report->fragment_query_interface_called
        && report->fragment_query_interface_succeeded
        && report->fragment_navigate_called
        && report->fragment_navigate_callback_called
        && report->fragment_navigate_callback_succeeded
        && report->fragment_navigate_callback_method == fragment_navigate_method
        && report->fragment_runtime_id_called
        && report->fragment_runtime_id_callback_called
        && report->fragment_runtime_id_callback_succeeded
        && report->fragment_runtime_id_callback_method == fragment_runtime_id_method
        && report->fragment_bounding_rectangle_called
        && report->fragment_bounding_rectangle_callback_called
        && report->fragment_bounding_rectangle_callback_succeeded
        && report->fragment_bounding_rectangle_callback_method == fragment_bounding_rectangle_method
        && report->fragment_embedded_roots_called
        && report->fragment_embedded_roots_callback_called
        && report->fragment_embedded_roots_callback_succeeded
        && report->fragment_embedded_roots_callback_method == fragment_embedded_roots_method
        && report->fragment_set_focus_called
        && report->fragment_set_focus_callback_called
        && report->fragment_set_focus_callback_succeeded
        && report->fragment_set_focus_callback_method == fragment_set_focus_method
        && report->fragment_root_called
        && report->fragment_root_callback_called
        && report->fragment_root_callback_succeeded
        && report->fragment_root_callback_method == fragment_root_method
        && report->fragment_root_query_interface_called
        && report->fragment_root_query_interface_succeeded
        && report->root_from_point_called
        && report->root_from_point_callback_called
        && report->root_from_point_callback_succeeded
        && report->root_from_point_returned_fragment
        && report->root_from_point_callback_method == root_from_point_method
        && report->root_get_focus_called
        && report->root_get_focus_callback_called
        && report->root_get_focus_callback_succeeded
        && report->root_get_focus_returned_fragment
        && report->root_get_focus_callback_method == root_get_focus_method
        && report->provider_release_called
        && report->window_destroyed;
#else
    (void)session;
    (void)provider_id;
    (void)object_token;
    (void)provider_options_method;
    (void)pattern_provider_method;
    (void)property_value_method;
    (void)host_raw_element_provider_method;
    (void)fragment_navigate_method;
    (void)fragment_runtime_id_method;
    (void)fragment_bounding_rectangle_method;
    (void)fragment_embedded_roots_method;
    (void)fragment_set_focus_method;
    (void)fragment_root_method;
    (void)root_from_point_method;
    (void)root_get_focus_method;
    (void)invoke_provider_invoke_method;
    (void)toggle_provider_toggle_method;
    (void)expand_collapse_provider_expand_method;
    (void)expand_collapse_provider_collapse_method;
    (void)scroll_item_provider_scroll_into_view_method;
    (void)selection_item_provider_select_method;
    (void)selection_item_provider_add_to_selection_method;
    (void)selection_item_provider_remove_from_selection_method;
    (void)selection_item_provider_get_is_selected_method;
    (void)selection_item_provider_get_selection_container_method;
    (void)range_value_provider_set_value_method;
    (void)range_value_provider_get_value_method;
    (void)range_value_provider_get_is_read_only_method;
    (void)range_value_provider_get_maximum_method;
    (void)range_value_provider_get_minimum_method;
    (void)range_value_provider_get_large_change_method;
    (void)range_value_provider_get_small_change_method;
    (void)window_provider_close_method;
    (void)window_provider_get_can_maximize_method;
    (void)window_provider_get_can_minimize_method;
    (void)window_provider_get_is_modal_method;
    (void)window_provider_get_visual_state_method;
    (void)window_provider_get_interaction_state_method;
    (void)advise_events_advise_method;
    (void)advise_events_unadvise_method;
    (void)callback;
    (void)frame_callback;
    (void)value_callback;
    (void)uint32_array_callback;
    (void)rectangle_callback;
    (void)boolean_callback;
    (void)pattern_callback;
    (void)state_callback;
    (void)range_value_callback;
    (void)range_value_query_callback;
    (void)window_query_callback;
    (void)callback_context;
    if (report != 0) {
        memset(report, 0, sizeof(*report));
    }
    return 0;
#endif
}

void *a11y_uia_create_callback_provider_host_window(
    uint64_t session,
    uint64_t provider_id,
    uint64_t object_token,
    uint32_t provider_options_method,
    uint32_t pattern_provider_method,
    uint32_t property_value_method,
    uint32_t host_raw_element_provider_method,
    uint32_t fragment_navigate_method,
    uint32_t fragment_runtime_id_method,
    uint32_t fragment_bounding_rectangle_method,
    uint32_t fragment_embedded_roots_method,
    uint32_t fragment_set_focus_method,
    uint32_t fragment_root_method,
    uint32_t root_from_point_method,
    uint32_t root_get_focus_method,
    uint32_t invoke_provider_invoke_method,
    uint32_t toggle_provider_toggle_method,
    uint32_t expand_collapse_provider_expand_method,
    uint32_t expand_collapse_provider_collapse_method,
    uint32_t scroll_item_provider_scroll_into_view_method,
    uint32_t selection_item_provider_select_method,
    uint32_t selection_item_provider_add_to_selection_method,
    uint32_t selection_item_provider_remove_from_selection_method,
    uint32_t selection_item_provider_get_is_selected_method,
    uint32_t selection_item_provider_get_selection_container_method,
    uint32_t range_value_provider_set_value_method,
    uint32_t range_value_provider_get_value_method,
    uint32_t range_value_provider_get_is_read_only_method,
    uint32_t range_value_provider_get_maximum_method,
    uint32_t range_value_provider_get_minimum_method,
    uint32_t range_value_provider_get_large_change_method,
    uint32_t range_value_provider_get_small_change_method,
    uint32_t window_provider_close_method,
    uint32_t window_provider_get_can_maximize_method,
    uint32_t window_provider_get_can_minimize_method,
    uint32_t window_provider_get_is_modal_method,
    uint32_t window_provider_get_visual_state_method,
    uint32_t window_provider_get_interaction_state_method,
    uint32_t advise_events_advise_method,
    uint32_t advise_events_unadvise_method,
    a11y_uia_callback callback,
    a11y_uia_frame_callback frame_callback,
    a11y_uia_value_callback value_callback,
    a11y_uia_uint32_array_callback uint32_array_callback,
    a11y_uia_rectangle_callback rectangle_callback,
    a11y_uia_boolean_callback boolean_callback,
    a11y_uia_pattern_callback pattern_callback,
    a11y_uia_state_callback state_callback,
    a11y_uia_range_value_callback range_value_callback,
    a11y_uia_range_value_query_callback range_value_query_callback,
    a11y_uia_window_query_callback window_query_callback,
    void *callback_context) {
#if defined(_WIN32)
    HRESULT hr;
    HINSTANCE instance;
    WNDCLASSEXW wc;
    struct a11y_uia_live_callback_provider_host *host = 0;
    struct a11y_uia_callback_provider *provider = 0;
    uint32_t initialized_here = 0;

    if ((callback == 0 && frame_callback == 0) || session == 0 || provider_id == 0
        || object_token == 0
        || provider_options_method == 0 || pattern_provider_method == 0
        || property_value_method == 0 || host_raw_element_provider_method == 0
        || fragment_navigate_method == 0 || fragment_runtime_id_method == 0
        || fragment_bounding_rectangle_method == 0
        || fragment_embedded_roots_method == 0 || fragment_set_focus_method == 0
        || fragment_root_method == 0 || root_from_point_method == 0
        || root_get_focus_method == 0
        || invoke_provider_invoke_method == 0
        || toggle_provider_toggle_method == 0
        || expand_collapse_provider_expand_method == 0
        || expand_collapse_provider_collapse_method == 0
        || scroll_item_provider_scroll_into_view_method == 0
        || selection_item_provider_select_method == 0
        || selection_item_provider_add_to_selection_method == 0
        || selection_item_provider_remove_from_selection_method == 0
        || selection_item_provider_get_is_selected_method == 0
        || selection_item_provider_get_selection_container_method == 0
        || range_value_provider_set_value_method == 0
        || range_value_provider_get_value_method == 0
        || range_value_provider_get_is_read_only_method == 0
        || range_value_provider_get_maximum_method == 0
        || range_value_provider_get_minimum_method == 0
        || range_value_provider_get_large_change_method == 0
        || range_value_provider_get_small_change_method == 0
        || window_provider_close_method == 0
        || window_provider_get_can_maximize_method == 0
        || window_provider_get_can_minimize_method == 0
        || window_provider_get_is_modal_method == 0
        || window_provider_get_visual_state_method == 0
        || window_provider_get_interaction_state_method == 0
        || advise_events_advise_method == 0
        || advise_events_unadvise_method == 0
        || range_value_callback == 0
        || range_value_query_callback == 0
        || window_query_callback == 0) {
        return 0;
    }

    hr = CoInitializeEx(0, COINIT_APARTMENTTHREADED);
    if (SUCCEEDED(hr)) {
        initialized_here = 1;
    } else if (hr != RPC_E_CHANGED_MODE) {
        return 0;
    }

    host = (struct a11y_uia_live_callback_provider_host *)calloc(1, sizeof(*host));
    provider = (struct a11y_uia_callback_provider *)calloc(1, sizeof(*provider));
    if (host == 0 || provider == 0) {
        free(host);
        free(provider);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }

    provider->fragment_iface =
        (struct a11y_uia_callback_provider_fragment_iface *)
            calloc(1, sizeof(*provider->fragment_iface));
    provider->fragment_root_iface =
        (struct a11y_uia_callback_provider_fragment_root_iface *)
            calloc(1, sizeof(*provider->fragment_root_iface));
    provider->invoke_iface =
        (struct a11y_uia_callback_provider_invoke_iface *)
            calloc(1, sizeof(*provider->invoke_iface));
    provider->toggle_iface =
        (struct a11y_uia_callback_provider_toggle_iface *)
            calloc(1, sizeof(*provider->toggle_iface));
    provider->expand_collapse_iface =
        (struct a11y_uia_callback_provider_expand_collapse_iface *)
            calloc(1, sizeof(*provider->expand_collapse_iface));
    provider->scroll_item_iface =
        (struct a11y_uia_callback_provider_scroll_item_iface *)
            calloc(1, sizeof(*provider->scroll_item_iface));
    provider->selection_item_iface =
        (struct a11y_uia_callback_provider_selection_item_iface *)
            calloc(1, sizeof(*provider->selection_item_iface));
    provider->range_value_iface =
        (struct a11y_uia_callback_provider_range_value_iface *)
            calloc(1, sizeof(*provider->range_value_iface));
    provider->window_iface =
        (struct a11y_uia_callback_provider_window_iface *)
            calloc(1, sizeof(*provider->window_iface));
    provider->advise_events_iface =
        (struct a11y_uia_callback_provider_advise_events_iface *)
            calloc(1, sizeof(*provider->advise_events_iface));
    host->context =
        (struct a11y_uia_callback_provider_window_context *)
            calloc(1, sizeof(*host->context));
    if (provider->fragment_iface == 0 || provider->fragment_root_iface == 0
        || provider->invoke_iface == 0 || provider->toggle_iface == 0
        || provider->expand_collapse_iface == 0
        || provider->scroll_item_iface == 0
        || provider->selection_item_iface == 0
        || provider->range_value_iface == 0
        || provider->window_iface == 0
        || provider->advise_events_iface == 0
        || host->context == 0) {
        free(provider->fragment_iface);
        free(provider->fragment_root_iface);
        free(provider->invoke_iface);
        free(provider->toggle_iface);
        free(provider->expand_collapse_iface);
        free(provider->scroll_item_iface);
        free(provider->selection_item_iface);
        free(provider->range_value_iface);
        free(provider->window_iface);
        free(provider->advise_events_iface);
        free(host->context);
        free(provider);
        free(host);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }

    provider->lpVtbl = &a11y_uia_callback_provider_vtbl;
    provider->fragment_iface->lpVtbl = &a11y_uia_callback_fragment_vtbl;
    provider->fragment_iface->owner = provider;
    provider->fragment_root_iface->lpVtbl =
        &a11y_uia_callback_fragment_root_vtbl;
    provider->fragment_root_iface->owner = provider;
    provider->invoke_iface->lpVtbl = &a11y_uia_callback_invoke_vtbl;
    provider->invoke_iface->owner = provider;
    provider->toggle_iface->lpVtbl = &a11y_uia_callback_toggle_vtbl;
    provider->toggle_iface->owner = provider;
    provider->expand_collapse_iface->lpVtbl =
        &a11y_uia_callback_expand_collapse_vtbl;
    provider->expand_collapse_iface->owner = provider;
    provider->scroll_item_iface->lpVtbl = &a11y_uia_callback_scroll_item_vtbl;
    provider->scroll_item_iface->owner = provider;
    provider->selection_item_iface->lpVtbl =
        &a11y_uia_callback_selection_item_vtbl;
    provider->selection_item_iface->owner = provider;
    provider->range_value_iface->lpVtbl = &a11y_uia_callback_range_value_vtbl;
    provider->range_value_iface->owner = provider;
    provider->window_iface->lpVtbl = &a11y_uia_callback_window_vtbl;
    provider->window_iface->owner = provider;
    provider->advise_events_iface->lpVtbl =
        &a11y_uia_callback_advise_events_vtbl;
    provider->advise_events_iface->owner = provider;
    provider->refs = 1;
    provider->session = session;
    provider->provider = provider_id;
    provider->object_token = object_token;
    provider->provider_options_method = provider_options_method;
    provider->pattern_provider_method = pattern_provider_method;
    provider->property_value_method = property_value_method;
    provider->host_raw_element_provider_method = host_raw_element_provider_method;
    provider->fragment_navigate_method = fragment_navigate_method;
    provider->fragment_runtime_id_method = fragment_runtime_id_method;
    provider->fragment_bounding_rectangle_method = fragment_bounding_rectangle_method;
    provider->fragment_embedded_roots_method = fragment_embedded_roots_method;
    provider->fragment_set_focus_method = fragment_set_focus_method;
    provider->fragment_root_method = fragment_root_method;
    provider->root_from_point_method = root_from_point_method;
    provider->root_get_focus_method = root_get_focus_method;
    provider->invoke_provider_invoke_method = invoke_provider_invoke_method;
    provider->toggle_provider_toggle_method = toggle_provider_toggle_method;
    provider->expand_collapse_provider_expand_method =
        expand_collapse_provider_expand_method;
    provider->expand_collapse_provider_collapse_method =
        expand_collapse_provider_collapse_method;
    provider->scroll_item_provider_scroll_into_view_method =
        scroll_item_provider_scroll_into_view_method;
    provider->selection_item_provider_select_method =
        selection_item_provider_select_method;
    provider->selection_item_provider_add_to_selection_method =
        selection_item_provider_add_to_selection_method;
    provider->selection_item_provider_remove_from_selection_method =
        selection_item_provider_remove_from_selection_method;
    provider->selection_item_provider_get_is_selected_method =
        selection_item_provider_get_is_selected_method;
    provider->selection_item_provider_get_selection_container_method =
        selection_item_provider_get_selection_container_method;
    provider->range_value_provider_set_value_method =
        range_value_provider_set_value_method;
    provider->range_value_provider_get_value_method =
        range_value_provider_get_value_method;
    provider->range_value_provider_get_is_read_only_method =
        range_value_provider_get_is_read_only_method;
    provider->range_value_provider_get_maximum_method =
        range_value_provider_get_maximum_method;
    provider->range_value_provider_get_minimum_method =
        range_value_provider_get_minimum_method;
    provider->range_value_provider_get_large_change_method =
        range_value_provider_get_large_change_method;
    provider->range_value_provider_get_small_change_method =
        range_value_provider_get_small_change_method;
    provider->window_provider_close_method = window_provider_close_method;
    provider->window_provider_get_can_maximize_method =
        window_provider_get_can_maximize_method;
    provider->window_provider_get_can_minimize_method =
        window_provider_get_can_minimize_method;
    provider->window_provider_get_is_modal_method =
        window_provider_get_is_modal_method;
    provider->window_provider_get_visual_state_method =
        window_provider_get_visual_state_method;
    provider->window_provider_get_interaction_state_method =
        window_provider_get_interaction_state_method;
    provider->advise_events_advise_method = advise_events_advise_method;
    provider->advise_events_unadvise_method = advise_events_unadvise_method;
    provider->callback = callback;
    provider->frame_callback = frame_callback;
    provider->value_callback = value_callback;
    provider->uint32_array_callback = uint32_array_callback;
    provider->rectangle_callback = rectangle_callback;
    provider->boolean_callback = boolean_callback;
    provider->pattern_callback = pattern_callback;
    provider->state_callback = state_callback;
    provider->range_value_callback = range_value_callback;
    provider->range_value_query_callback = range_value_query_callback;
    provider->window_query_callback = window_query_callback;
    provider->callback_context = callback_context;
    provider->report = &host->report;
    host->report.coinitialized = 1;
    host->report.provider_created = 1;
    host->report.provider_final_ref_count = 1;

    instance = GetModuleHandleW(0);
    memset(&wc, 0, sizeof(wc));
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = a11y_uia_callback_provider_probe_window_proc;
    wc.hInstance = instance;
    wc.lpszClassName = a11y_uia_callback_provider_probe_class_name;
    if (RegisterClassExW(&wc) != 0 || GetLastError() == ERROR_CLASS_ALREADY_EXISTS) {
        host->report.window_class_registered = 1;
    } else {
        IRawElementProviderSimple_Release((IRawElementProviderSimple *)provider);
        free(host->context);
        free(host);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }

    host->hwnd = CreateWindowExW(0, a11y_uia_callback_provider_probe_class_name,
                                 L"A11yKit UIA Provider",
                                 WS_OVERLAPPEDWINDOW,
                                 CW_USEDEFAULT, CW_USEDEFAULT, 1, 1,
                                 0, 0, instance, 0);
    if (host->hwnd == 0) {
        IRawElementProviderSimple_Release((IRawElementProviderSimple *)provider);
        free(host->context);
        free(host);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }

    host->provider = provider;
    host->initialized_here = initialized_here;
    host->context->report = &host->report;
    host->context->provider = (IRawElementProviderSimple *)provider;
    SetWindowLongPtrW(host->hwnd, GWLP_USERDATA, (LONG_PTR)host->context);
    host->report.window_created = 1;
    (void)SendMessageW(host->hwnd, WM_GETOBJECT, 0, UiaRootObjectId);
    if (!host->report.return_raw_element_provider_nonzero) {
        SetWindowLongPtrW(host->hwnd, GWLP_USERDATA, 0);
        DestroyWindow(host->hwnd);
        IRawElementProviderSimple_Release((IRawElementProviderSimple *)provider);
        free(host->context);
        free(host);
        if (initialized_here) {
            CoUninitialize();
        }
        return 0;
    }

    return host;
#else
    (void)session;
    (void)provider_id;
    (void)object_token;
    (void)provider_options_method;
    (void)pattern_provider_method;
    (void)property_value_method;
    (void)host_raw_element_provider_method;
    (void)fragment_navigate_method;
    (void)fragment_runtime_id_method;
    (void)fragment_bounding_rectangle_method;
    (void)fragment_embedded_roots_method;
    (void)fragment_set_focus_method;
    (void)fragment_root_method;
    (void)root_from_point_method;
    (void)root_get_focus_method;
    (void)invoke_provider_invoke_method;
    (void)toggle_provider_toggle_method;
    (void)expand_collapse_provider_expand_method;
    (void)expand_collapse_provider_collapse_method;
    (void)scroll_item_provider_scroll_into_view_method;
    (void)selection_item_provider_select_method;
    (void)selection_item_provider_add_to_selection_method;
    (void)selection_item_provider_remove_from_selection_method;
    (void)selection_item_provider_get_is_selected_method;
    (void)selection_item_provider_get_selection_container_method;
    (void)range_value_provider_set_value_method;
    (void)range_value_provider_get_value_method;
    (void)range_value_provider_get_is_read_only_method;
    (void)range_value_provider_get_maximum_method;
    (void)range_value_provider_get_minimum_method;
    (void)range_value_provider_get_large_change_method;
    (void)range_value_provider_get_small_change_method;
    (void)window_provider_close_method;
    (void)window_provider_get_can_maximize_method;
    (void)window_provider_get_can_minimize_method;
    (void)window_provider_get_is_modal_method;
    (void)window_provider_get_visual_state_method;
    (void)window_provider_get_interaction_state_method;
    (void)advise_events_advise_method;
    (void)advise_events_unadvise_method;
    (void)callback;
    (void)frame_callback;
    (void)value_callback;
    (void)uint32_array_callback;
    (void)rectangle_callback;
    (void)boolean_callback;
    (void)pattern_callback;
    (void)state_callback;
    (void)range_value_callback;
    (void)range_value_query_callback;
    (void)window_query_callback;
    (void)callback_context;
    return 0;
#endif
}

/* An application's own window answering for the provider: UI Automation asks
   the window a screen reader is looking at, so the provider must be reachable
   from that window, not from a window of the bridge's own. The window's
   procedure is replaced by one that answers the root query with the provider
   and hands everything else to the procedure it replaced. */
#if defined(_WIN32)
static const wchar_t a11y_uia_attachment_property[] = L"A11yKitUiaAttachment";

struct a11y_uia_window_attachment {
    WNDPROC previous;
    IRawElementProviderSimple *provider;
};

static void a11y_uia_release_attachment(HWND hwnd) {
    struct a11y_uia_window_attachment *attachment =
        (struct a11y_uia_window_attachment *)GetPropW(hwnd, a11y_uia_attachment_property);
    if (attachment == 0) {
        return;
    }
    RemovePropW(hwnd, a11y_uia_attachment_property);
    if (attachment->provider != 0) {
        IRawElementProviderSimple_Release(attachment->provider);
    }
    free(attachment);
}

static LRESULT CALLBACK a11y_uia_attached_window_proc(
    HWND hwnd,
    UINT message,
    WPARAM wparam,
    LPARAM lparam) {
    struct a11y_uia_window_attachment *attachment =
        (struct a11y_uia_window_attachment *)GetPropW(hwnd, a11y_uia_attachment_property);
    WNDPROC previous;

    if (attachment == 0) {
        return DefWindowProcW(hwnd, message, wparam, lparam);
    }
    previous = attachment->previous;
    if (message == WM_GETOBJECT && (LONG)lparam == UiaRootObjectId
        && attachment->provider != 0) {
        return UiaReturnRawElementProvider(hwnd, wparam, lparam, attachment->provider);
    }
    if (message == WM_NCDESTROY) {
        SetWindowLongPtrW(hwnd, GWLP_WNDPROC, (LONG_PTR)previous);
        /* A window being destroyed releases its providers. */
        UiaReturnRawElementProvider(hwnd, 0, 0, 0);
        a11y_uia_release_attachment(hwnd);
    }
    return CallWindowProcW(previous, hwnd, message, wparam, lparam);
}

static void a11y_uia_detach_window(HWND hwnd) {
    if (hwnd == 0 || GetPropW(hwnd, a11y_uia_attachment_property) == 0) {
        return;
    }
    {
        struct a11y_uia_window_attachment *attachment =
            (struct a11y_uia_window_attachment *)GetPropW(hwnd, a11y_uia_attachment_property);
        /* Put the replaced procedure back only while ours is still the one
           installed; someone who replaced it after us chains to ours. */
        if ((WNDPROC)GetWindowLongPtrW(hwnd, GWLP_WNDPROC) == a11y_uia_attached_window_proc) {
            SetWindowLongPtrW(hwnd, GWLP_WNDPROC, (LONG_PTR)attachment->previous);
            a11y_uia_release_attachment(hwnd);
        } else if (attachment->provider != 0) {
            IRawElementProviderSimple_Release(attachment->provider);
            attachment->provider = 0;
        }
    }
    UiaReturnRawElementProvider(hwnd, 0, 0, 0);
}
#endif

#if defined(_WIN32)
/* Make Hwnd answer UI Automation's root query with Provider (held). */
static uint32_t a11y_uia_attach_provider(HWND hwnd, struct a11y_uia_callback_provider *provider) {
    struct a11y_uia_window_attachment *attachment;
    WNDPROC previous;

    if (provider == 0 || hwnd == 0 || !IsWindow(hwnd)) {
        return 0;
    }
    a11y_uia_detach_window(hwnd);

    attachment = (struct a11y_uia_window_attachment *)calloc(1, sizeof(*attachment));
    if (attachment == 0) {
        return 0;
    }
    attachment->provider = (IRawElementProviderSimple *)provider;
    IRawElementProviderSimple_AddRef(attachment->provider);
    if (!SetPropW(hwnd, a11y_uia_attachment_property, attachment)) {
        IRawElementProviderSimple_Release(attachment->provider);
        free(attachment);
        return 0;
    }
    previous = (WNDPROC)SetWindowLongPtrW(hwnd, GWLP_WNDPROC, (LONG_PTR)a11y_uia_attached_window_proc);
    if (previous == 0) {
        a11y_uia_release_attachment(hwnd);
        return 0;
    }
    attachment->previous = previous;
    /* The provider's host is now the application's window, so UI Automation
       merges it with what the window itself provides (title, frame). */
    provider->host_hwnd = hwnd;
    return 1;
}
#endif

/* Hand the provider of a callback host to the application's window Window.
   Returns 1 when the window now answers for it. */
uint32_t a11y_uia_attach_callback_provider_host_window(void *handle, void *window) {
#if defined(_WIN32)
    struct a11y_uia_live_callback_provider_host *host =
        (struct a11y_uia_live_callback_provider_host *)handle;
    if (host == 0 || host->provider == 0) {
        return 0;
    }
    if (!a11y_uia_attach_provider((HWND)window, host->provider)) {
        return 0;
    }
    host->attached_hwnd = (HWND)window;
    return 1;
#else
    (void)handle;
    (void)window;
    return 0;
#endif
}

#if defined(_WIN32)
/* The fragment root an element named by Root_Provider belongs to: the
   host's own provider, or the root of one of its further windows. */
static struct a11y_uia_callback_provider *a11y_uia_host_root(
    struct a11y_uia_live_callback_provider_host *host,
    uint64_t root_provider) {
    int index;
    for (index = 0; index < A11Y_UIA_MAX_WINDOWS; ++index) {
        if (host->window_roots[index] != 0
            && host->window_roots[index]->provider == root_provider) {
            return host->window_roots[index];
        }
    }
    return host->provider;
}
#endif

/* Make the application's further window Window answer for the element that
   Provider and Object name, as a fragment root of its own. Returns 1 when
   it does. */
uint32_t a11y_uia_attach_element_to_window(void *handle, void *window,
                                           uint64_t provider_id, uint64_t object_token) {
#if defined(_WIN32)
    struct a11y_uia_live_callback_provider_host *host =
        (struct a11y_uia_live_callback_provider_host *)handle;
    struct a11y_uia_callback_provider *root;
    int index;
    int slot = -1;

    if (host == 0 || host->provider == 0 || window == 0 || provider_id == 0) {
        return 0;
    }
    for (index = 0; index < A11Y_UIA_MAX_WINDOWS; ++index) {
        if (host->window_hwnds[index] == (HWND)window
            || (slot < 0 && host->window_hwnds[index] == 0)) {
            slot = index;
            if (host->window_hwnds[index] == (HWND)window) {
                break;
            }
        }
    }
    if (slot < 0) {
        return 0;
    }
    if (host->window_roots[slot] != 0) {
        a11y_uia_callback_provider_release((IRawElementProviderSimple *)host->window_roots[slot]);
        host->window_roots[slot] = 0;
    }
    root = a11y_uia_callback_provider_clone(host->provider, provider_id, object_token);
    if (root == 0) {
        return 0;
    }
    /* A window's element is the root of its own fragment. */
    a11y_uia_callback_provider_release((IRawElementProviderSimple *)root->root);
    root->root = 0;
    if (!a11y_uia_attach_provider((HWND)window, root)) {
        a11y_uia_callback_provider_release((IRawElementProviderSimple *)root);
        return 0;
    }
    host->window_hwnds[slot] = (HWND)window;
    host->window_roots[slot] = root;
    return 1;
#else
    (void)handle;
    (void)window;
    (void)provider_id;
    (void)object_token;
    return 0;
#endif
}

/* Raise Event_Id on the element Provider and Object name, in the fragment
   whose root Root_Provider names. Structure 1 raises a children-changed
   structure event instead. */
a11y_uia_hresult a11y_uia_raise_element_event(void *handle,
                                              uint64_t root_provider,
                                              uint64_t provider_id,
                                              uint64_t object_token,
                                              uint32_t event_id,
                                              uint32_t structure) {
#if defined(_WIN32)
    struct a11y_uia_live_callback_provider_host *host =
        (struct a11y_uia_live_callback_provider_host *)handle;
    struct a11y_uia_callback_provider *root;
    struct a11y_uia_callback_provider *element;
    HRESULT hr;

    if (host == 0 || host->provider == 0 || provider_id == 0) {
        return E_INVALIDARG;
    }
    root = a11y_uia_host_root(host, root_provider);
    element = a11y_uia_callback_element_for(root, provider_id, object_token);
    if (element == 0) {
        return E_OUTOFMEMORY;
    }
    if (structure != 0) {
        SAFEARRAY *ids = 0;
        hr = IRawElementProviderFragment_GetRuntimeId(
            (IRawElementProviderFragment *)element->fragment_iface, &ids);
        if (SUCCEEDED(hr) && ids != 0) {
            int *values = 0;
            LONG upper = -1;
            SafeArrayGetUBound(ids, 1, &upper);
            if (SUCCEEDED(SafeArrayAccessData(ids, (void **)&values))) {
                hr = UiaRaiseStructureChangedEvent(
                    (IRawElementProviderSimple *)element,
                    StructureChangeType_ChildrenInvalidated, values, (int)(upper + 1));
                SafeArrayUnaccessData(ids);
            }
            SafeArrayDestroy(ids);
        }
    } else {
        if (a11y_uia_tracing()) {
            a11y_uia_trace("raise begin", provider_id, (long)event_id, S_OK, (long long)root->provider);
        }
        hr = UiaRaiseAutomationEvent((IRawElementProviderSimple *)element, (EVENTID)event_id);
        if (a11y_uia_tracing()) {
            a11y_uia_trace("raise end", provider_id, (long)event_id, hr, 0);
        }
    }
    a11y_uia_callback_provider_release((IRawElementProviderSimple *)element);
    return (a11y_uia_hresult)hr;
#else
    (void)handle;
    (void)root_provider;
    (void)provider_id;
    (void)object_token;
    (void)event_id;
    (void)structure;
    return (a11y_uia_hresult)-2147467259;
#endif
}

/* 1 when UI Automation in this process knows of a client listening for
   events; 0 when it would drop a raised event unsent. */
uint32_t a11y_uia_clients_listening(void) {
#if defined(_WIN32)
    return UiaClientsAreListening() ? 1u : 0u;
#else
    return 0u;
#endif
}

/* Let the host's provider, and every element reached from it, navigate the
   tree through Callback. */
void a11y_uia_set_callback_provider_host_navigation(
    void *handle,
    a11y_uia_navigation_callback callback) {
#if defined(_WIN32)
    struct a11y_uia_live_callback_provider_host *host =
        (struct a11y_uia_live_callback_provider_host *)handle;
    if (host != 0 && host->provider != 0) {
        host->provider->navigation_callback = callback;
    }
#else
    (void)handle;
    (void)callback;
#endif
}

/* UI Automation asks the host window for its provider with WM_GETOBJECT,
   sent to the thread that owns the window; answer whatever is waiting. */
void a11y_uia_pump_callback_provider_host_window(void *handle) {
#if defined(_WIN32)
    struct a11y_uia_live_callback_provider_host *host =
        (struct a11y_uia_live_callback_provider_host *)handle;
    MSG message;
    if (host == 0 || host->hwnd == 0) {
        return;
    }
    while (PeekMessageW(&message, host->hwnd, 0, 0, PM_REMOVE)) {
        TranslateMessage(&message);
        DispatchMessageW(&message);
    }
#else
    (void)handle;
#endif
}

void a11y_uia_destroy_callback_provider_host_window(void *handle) {
#if defined(_WIN32)
    struct a11y_uia_live_callback_provider_host *host =
        (struct a11y_uia_live_callback_provider_host *)handle;
    if (host == 0) {
        return;
    }
    if (host->attached_hwnd != 0) {
        if (IsWindow(host->attached_hwnd)) {
            a11y_uia_detach_window(host->attached_hwnd);
        }
        host->attached_hwnd = 0;
    }
    {
        int index;
        for (index = 0; index < A11Y_UIA_MAX_WINDOWS; ++index) {
            if (host->window_hwnds[index] != 0 && IsWindow(host->window_hwnds[index])) {
                a11y_uia_detach_window(host->window_hwnds[index]);
            }
            if (host->window_roots[index] != 0) {
                a11y_uia_callback_provider_release(
                    (IRawElementProviderSimple *)host->window_roots[index]);
            }
            host->window_hwnds[index] = 0;
            host->window_roots[index] = 0;
        }
    }
    if (host->hwnd != 0) {
        SetWindowLongPtrW(host->hwnd, GWLP_USERDATA, 0);
        DestroyWindow(host->hwnd);
        host->hwnd = 0;
    }
    if (host->provider != 0) {
        IRawElementProviderSimple_Release
            ((IRawElementProviderSimple *)host->provider);
        host->provider = 0;
    }
    free(host->context);
    if (host->initialized_here) {
        CoUninitialize();
    }
    free(host);
#else
    (void)handle;
#endif
}

/* A message for a screen reader to speak, by UiaRaiseNotificationEvent
 * (Windows 10 1709 and later), looked up when first used so that older
 * systems still load the bridge: there it reports E_NOTIMPL. Text is
 * UTF-16, NUL-terminated; an assertive one interrupts what is spoken. */
a11y_uia_hresult a11y_uia_raise_notification(void *handle,
                                             const uint16_t *text,
                                             uint32_t assertive) {
#if defined(_WIN32)
    typedef HRESULT (WINAPI *notification_fn)(IRawElementProviderSimple *, int, int, BSTR, BSTR);
    static notification_fn raise = 0;
    static int looked_up = 0;
    struct a11y_uia_live_callback_provider_host *host =
        (struct a11y_uia_live_callback_provider_host *)handle;
    BSTR display;
    BSTR activity;
    HRESULT hr;

    if (host == 0 || host->provider == 0 || text == 0) {
        return E_INVALIDARG;
    }
    if (!looked_up) {
        HMODULE core = GetModuleHandleW(L"UIAutomationCore.dll");
        if (core == 0) {
            core = LoadLibraryW(L"UIAutomationCore.dll");
        }
        if (core != 0) {
            raise = (notification_fn)(void (*)(void))GetProcAddress(core, "UiaRaiseNotificationEvent");
        }
        looked_up = 1;
    }
    if (raise == 0) {
        return E_NOTIMPL;
    }
    display = SysAllocString((const OLECHAR *)text);
    activity = SysAllocString(L"a11ykit.announcement");
    if (display == 0 || activity == 0) {
        SysFreeString(display);
        SysFreeString(activity);
        return E_OUTOFMEMORY;
    }
    /* NotificationKind_Other = 4; NotificationProcessing_ImportantMostRecent
     * = 1 for an assertive message, NotificationProcessing_MostRecent = 4
     * for a polite one. */
    hr = raise((IRawElementProviderSimple *)host->provider, 4, assertive ? 1 : 4, display, activity);
    SysFreeString(display);
    SysFreeString(activity);
    return (a11y_uia_hresult)hr;
#else
    (void)handle;
    (void)text;
    (void)assertive;
    return (a11y_uia_hresult)-2147467259;
#endif
}

a11y_uia_hresult a11y_uia_raise_automation_event(void *handle,
                                                 uint32_t event_id) {
#if defined(_WIN32)
    struct a11y_uia_live_callback_provider_host *host =
        (struct a11y_uia_live_callback_provider_host *)handle;
    if (host == 0 || host->provider == 0 || event_id == 0) {
        return E_INVALIDARG;
    }
    return (a11y_uia_hresult)UiaRaiseAutomationEvent
        ((IRawElementProviderSimple *)host->provider, (EVENTID)event_id);
#else
    (void)handle;
    (void)event_id;
    return (a11y_uia_hresult)-2147467259;
#endif
}
