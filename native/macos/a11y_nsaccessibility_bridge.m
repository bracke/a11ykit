/*
 * Minimal NSAccessibility ABI bridge.
 *
 * This file intentionally contains no accessibility semantics. Role mapping,
 * attribute/action selection, exposure policy, event coalescing, and provider
 * dispatch live in Ada backend-private packages.
 */

#import <Foundation/Foundation.h>
#if defined(__APPLE__) && defined(__MACH__)
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <objc/message.h>
#import <objc/runtime.h>
#endif
#include <limits.h>
#include <stdint.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#define A11Y_NSAX_MAX_UTF8_BYTES 65536u
#define A11Y_NSAX_MAX_ARRAY_COUNT 4096u

typedef int (*a11y_nsax_callback)(unsigned long long session,
                                  unsigned long long node,
                                  unsigned int selector,
                                  unsigned int operand,
                                  void *context);

typedef int (*a11y_nsax_value_callback)(unsigned long long session,
                                        unsigned long long node,
                                        unsigned int selector,
                                        unsigned int operand,
                                        unsigned int *value_kind,
                                        unsigned int *items,
                                        unsigned long long item_capacity,
                                        unsigned long long *item_count,
                                        char *utf8,
                                        unsigned long long utf8_capacity,
                                        unsigned long long *utf8_used,
                                        void *context);

typedef int (*a11y_nsax_object_callback)(unsigned long long session,
                                         unsigned long long node,
                                         unsigned int selector,
                                         unsigned int operand,
                                         long long point_x,
                                         long long point_y,
                                         unsigned long long *items,
                                         unsigned long long item_capacity,
                                         unsigned long long *item_count,
                                         void *context);

enum {
    A11Y_NSAX_SELECTOR_ATTRIBUTE_NAMES = 1u,
    A11Y_NSAX_SELECTOR_ATTRIBUTE_VALUE = 2u,
    A11Y_NSAX_SELECTOR_IS_ATTRIBUTE_SETTABLE = 3u,
    A11Y_NSAX_SELECTOR_SET_VALUE = 4u,
    A11Y_NSAX_SELECTOR_ACTION_NAMES = 5u,
    A11Y_NSAX_SELECTOR_PERFORM_ACTION = 6u,
    A11Y_NSAX_SELECTOR_PARENT = 7u,
    A11Y_NSAX_SELECTOR_CHILDREN = 8u,
    A11Y_NSAX_SELECTOR_CHILD_AT_INDEX = 9u,
    A11Y_NSAX_SELECTOR_HIT_TEST = 10u,
    A11Y_NSAX_SELECTOR_FOCUSED_UI_ELEMENT = 11u,
    A11Y_NSAX_SELECTOR_POST_NOTIFICATION = 12u,
    /* A node's text, and a selection a screen reader sets in it: first
       where it starts, then where it ends, in UTF-16 code units. */
    A11Y_NSAX_SELECTOR_TEXT_STATE = 13u,
    A11Y_NSAX_SELECTOR_SELECT_TEXT_FIRST = 14u,
    A11Y_NSAX_SELECTOR_SELECT_TEXT_LAST = 15u,
    /* The lines a node's text is laid out in. */
    A11Y_NSAX_SELECTOR_LINES = 16u,
    A11Y_NSAX_SELECTOR_RANGE_PRESENT = 17u,
    A11Y_NSAX_SELECTOR_RANGE_CURRENT = 18u,
    A11Y_NSAX_SELECTOR_RANGE_MIN = 19u,
    A11Y_NSAX_SELECTOR_RANGE_MAX = 20u,
    A11Y_NSAX_SELECTOR_RANGE_WRITABLE = 21u,
    A11Y_NSAX_SELECTOR_RANGE_SET = 22u
};

enum {
    A11Y_NSAX_VALUE_NONE = 0u,
    A11Y_NSAX_VALUE_ATTRIBUTE_ARRAY = 1u,
    A11Y_NSAX_VALUE_ACTION_ARRAY = 2u,
    A11Y_NSAX_VALUE_UTF8_STRING = 3u,
    A11Y_NSAX_VALUE_BOOLEAN = 4u,
    A11Y_NSAX_VALUE_INTEGER = 5u,
    A11Y_NSAX_VALUE_ROLE = 6u,
    A11Y_NSAX_VALUE_RECTANGLE = 7u,
    /* UTF-8 text, with items: the caret plus one (0: none), and the
       selected run's start and end, in UTF-16 code units. */
    A11Y_NSAX_VALUE_TEXT = 8u,
    /* Items: how many lines, then for each its first UTF-16 code unit and
       its left, top, width and height in the window's pixels. */
    A11Y_NSAX_VALUE_LINES = 9u
};

#define A11Y_NSAX_MAX_LINES 256u

enum {
    A11Y_NSAX_ATTRIBUTE_ROLE = 1u,
    A11Y_NSAX_ATTRIBUTE_TITLE = 2u,
    A11Y_NSAX_ATTRIBUTE_LABEL = 3u,
    A11Y_NSAX_ATTRIBUTE_DESCRIPTION = 4u,
    A11Y_NSAX_ATTRIBUTE_HELP = 5u,
    A11Y_NSAX_ATTRIBUTE_PLACEHOLDER = 6u,
    A11Y_NSAX_ATTRIBUTE_VALUE_TEXT = 7u,
    A11Y_NSAX_ATTRIBUTE_KEYBOARD_SHORTCUT = 8u,
    A11Y_NSAX_ATTRIBUTE_LOCALE = 9u,
    A11Y_NSAX_ATTRIBUTE_ORIENTATION = 10u,
    A11Y_NSAX_ATTRIBUTE_POSITION_IN_SET = 11u,
    A11Y_NSAX_ATTRIBUTE_SIZE_OF_SET = 12u,
    A11Y_NSAX_ATTRIBUTE_HIERARCHICAL_LEVEL = 13u,
    A11Y_NSAX_ATTRIBUTE_HEADING_LEVEL = 14u,
    A11Y_NSAX_ATTRIBUTE_LANDMARK = 15u,
    A11Y_NSAX_ATTRIBUTE_IDENTIFIER = 16u,
    A11Y_NSAX_ATTRIBUTE_FRAME = 17u,
    A11Y_NSAX_ATTRIBUTE_ENABLED = 18u,
    A11Y_NSAX_ATTRIBUTE_FOCUSED = 19u,
    A11Y_NSAX_ATTRIBUTE_SELECTED = 20u,
    A11Y_NSAX_ATTRIBUTE_REQUIRED = 21u,
    A11Y_NSAX_ATTRIBUTE_MODAL = 22u,
    A11Y_NSAX_RELATION_LABELLED_BY = 1001u,
    A11Y_NSAX_RELATION_LABEL_FOR = 1002u,
    A11Y_NSAX_RELATION_CONTROLLED_BY = 1003u,
    A11Y_NSAX_RELATION_CONTROLLER_FOR = 1004u,
    A11Y_NSAX_RELATION_FLOWS_TO = 1005u,
    A11Y_NSAX_RELATION_FLOWS_FROM = 1006u,
    A11Y_NSAX_RELATION_MEMBER_OF = 1007u,
    A11Y_NSAX_RELATION_DETAILS = 1008u,
    A11Y_NSAX_RELATION_DETAILS_FOR = 1009u,
    A11Y_NSAX_RELATION_ERROR_MESSAGE = 1010u,
    A11Y_NSAX_RELATION_ERROR_FOR = 1011u,
    A11Y_NSAX_RELATION_ACTIVE_DESCENDANT = 1012u,
    A11Y_NSAX_RELATION_POPUP_FOR = 1013u,
    A11Y_NSAX_RELATION_POPUP_CONTROLLED_BY = 1014u
};

enum {
    A11Y_NSAX_ACTION_ACTIVATE = 1u,
    A11Y_NSAX_ACTION_PRESS = 2u,
    A11Y_NSAX_ACTION_TOGGLE = 3u,
    A11Y_NSAX_ACTION_EXPAND = 4u,
    A11Y_NSAX_ACTION_COLLAPSE = 5u,
    A11Y_NSAX_ACTION_SHOW_MENU = 6u,
    A11Y_NSAX_ACTION_DISMISS = 7u,
    A11Y_NSAX_ACTION_INCREMENT = 8u,
    A11Y_NSAX_ACTION_DECREMENT = 9u,
    A11Y_NSAX_ACTION_SELECT_ITEM = 10u,
    A11Y_NSAX_ACTION_DESELECT = 11u,
    A11Y_NSAX_ACTION_CLEAR_SELECTION = 12u,
    A11Y_NSAX_ACTION_SCROLL_INTO_VIEW = 13u,
    A11Y_NSAX_ACTION_SET_FOCUS = 14u,
    A11Y_NSAX_ACTION_OPEN = 15u,
    A11Y_NSAX_ACTION_CLOSE = 16u
};

enum {
    A11Y_NSAX_NOTIFICATION_FOCUSED_UI_ELEMENT_CHANGED = 1u,
    A11Y_NSAX_NOTIFICATION_TITLE_CHANGED = 2u,
    A11Y_NSAX_NOTIFICATION_VALUE_CHANGED = 3u,
    A11Y_NSAX_NOTIFICATION_SELECTED_CHILDREN_CHANGED = 4u,
    A11Y_NSAX_NOTIFICATION_SELECTED_TEXT_CHANGED = 5u,
    A11Y_NSAX_NOTIFICATION_ROW_COUNT_CHANGED = 6u,
    A11Y_NSAX_NOTIFICATION_LAYOUT_CHANGED = 7u,
    A11Y_NSAX_NOTIFICATION_UI_ELEMENT_DESTROYED = 8u,
    A11Y_NSAX_NOTIFICATION_WINDOW_CREATED = 9u,
    A11Y_NSAX_NOTIFICATION_WINDOW_MOVED = 10u,
    A11Y_NSAX_NOTIFICATION_WINDOW_RESIZED = 11u,
    A11Y_NSAX_NOTIFICATION_MAIN_WINDOW_CHANGED = 12u,
    A11Y_NSAX_NOTIFICATION_ANNOUNCEMENT_REQUESTED = 13u,
    A11Y_NSAX_NOTIFICATION_LIVE_REGION_CHANGED = 14u
};

enum {
    A11Y_NSAX_PROBE_ELEMENT_CREATED = 1u << 0,
    A11Y_NSAX_PROBE_IDENTITY_MATCHED = 1u << 1,
    A11Y_NSAX_PROBE_ATTRIBUTE_NAMES_DISPATCHED = 1u << 2,
    A11Y_NSAX_PROBE_ATTRIBUTE_VALUE_DISPATCHED = 1u << 3,
    A11Y_NSAX_PROBE_SETTABLE_DISPATCHED = 1u << 4,
    A11Y_NSAX_PROBE_ACTION_NAMES_DISPATCHED = 1u << 5,
    A11Y_NSAX_PROBE_PARENT_DISPATCHED = 1u << 6,
    A11Y_NSAX_PROBE_CHILDREN_DISPATCHED = 1u << 7,
    A11Y_NSAX_PROBE_CHILD_AT_INDEX_DISPATCHED = 1u << 8,
    A11Y_NSAX_PROBE_HIT_TEST_DISPATCHED = 1u << 9,
    A11Y_NSAX_PROBE_FOCUSED_DISPATCHED = 1u << 10,
    A11Y_NSAX_PROBE_NOTIFICATION_DISPATCHED = 1u << 11,
    A11Y_NSAX_PROBE_RELEASED = 1u << 12
};

enum {
    A11Y_NSAX_PUBLIC_AX_PROBE_TRUST_CHECKED = 1u << 0,
    A11Y_NSAX_PUBLIC_AX_PROBE_APPLICATION_CREATED = 1u << 1,
    A11Y_NSAX_PUBLIC_AX_PROBE_ATTRIBUTE_NAMES_ATTEMPTED = 1u << 2,
    A11Y_NSAX_PUBLIC_AX_PROBE_ROLE_ATTEMPTED = 1u << 3,
    A11Y_NSAX_PUBLIC_AX_PROBE_WINDOWS_ATTEMPTED = 1u << 4,
    A11Y_NSAX_PUBLIC_AX_PROBE_WINDOW_CHILDREN_ATTEMPTED = 1u << 5,
    A11Y_NSAX_PUBLIC_AX_PROBE_ROOT_ROLE_ATTEMPTED = 1u << 6,
    A11Y_NSAX_PUBLIC_AX_PROBE_RELEASED = 1u << 7
};

#if defined(__APPLE__) && defined(__MACH__)
static unsigned int a11y_nsax_positive_index_operand(NSInteger index) {
    if (index < 0 || (unsigned long long)index >= UINT_MAX) {
        return 0u;
    }
    return (unsigned int)index + 1u;
}

static NSString *a11y_nsax_attribute_name(unsigned int attribute) {
    switch (attribute) {
        case A11Y_NSAX_ATTRIBUTE_ROLE:
            return @"AXRole";
        case A11Y_NSAX_ATTRIBUTE_TITLE:
            return @"AXTitle";
        case A11Y_NSAX_ATTRIBUTE_LABEL:
            return @"AXLabel";
        case A11Y_NSAX_ATTRIBUTE_DESCRIPTION:
            return @"AXDescription";
        case A11Y_NSAX_ATTRIBUTE_HELP:
            return @"AXHelp";
        case A11Y_NSAX_ATTRIBUTE_PLACEHOLDER:
            return @"AXPlaceholderValue";
        case A11Y_NSAX_ATTRIBUTE_VALUE_TEXT:
            return @"AXValue";
        case A11Y_NSAX_ATTRIBUTE_KEYBOARD_SHORTCUT:
            return @"AXMenuItemCmdChar";
        case A11Y_NSAX_ATTRIBUTE_LOCALE:
            return @"AXLanguage";
        case A11Y_NSAX_ATTRIBUTE_ORIENTATION:
            return @"AXOrientation";
        case A11Y_NSAX_ATTRIBUTE_POSITION_IN_SET:
            return @"AXARIAPosInSet";
        case A11Y_NSAX_ATTRIBUTE_SIZE_OF_SET:
            return @"AXARIASetSize";
        case A11Y_NSAX_ATTRIBUTE_HIERARCHICAL_LEVEL:
            return @"AXDisclosureLevel";
        case A11Y_NSAX_ATTRIBUTE_HEADING_LEVEL:
            return @"AXHeadingLevel";
        case A11Y_NSAX_ATTRIBUTE_LANDMARK:
            return @"AXLandmarkType";
        case A11Y_NSAX_ATTRIBUTE_IDENTIFIER:
            return @"AXIdentifier";
        case A11Y_NSAX_ATTRIBUTE_FRAME:
            return @"AXFrame";
        case A11Y_NSAX_ATTRIBUTE_ENABLED:
            return @"AXEnabled";
        case A11Y_NSAX_ATTRIBUTE_FOCUSED:
            return @"AXFocused";
        case A11Y_NSAX_ATTRIBUTE_SELECTED:
            return @"AXSelected";
        case A11Y_NSAX_ATTRIBUTE_REQUIRED:
            return @"AXRequired";
        case A11Y_NSAX_ATTRIBUTE_MODAL:
            return @"AXModal";
        case A11Y_NSAX_RELATION_LABELLED_BY:
            return @"AXTitleUIElement";
        case A11Y_NSAX_RELATION_LABEL_FOR:
            return @"AXServesAsTitleForUIElements";
        case A11Y_NSAX_RELATION_CONTROLLED_BY:
        case A11Y_NSAX_RELATION_CONTROLLER_FOR:
        case A11Y_NSAX_RELATION_FLOWS_TO:
        case A11Y_NSAX_RELATION_FLOWS_FROM:
        case A11Y_NSAX_RELATION_POPUP_FOR:
        case A11Y_NSAX_RELATION_POPUP_CONTROLLED_BY:
            return @"AXLinkedUIElements";
        case A11Y_NSAX_RELATION_MEMBER_OF:
            return @"AXSharedFocusElements";
        case A11Y_NSAX_RELATION_DETAILS:
        case A11Y_NSAX_RELATION_DETAILS_FOR:
            return @"AXDetailsElements";
        case A11Y_NSAX_RELATION_ERROR_MESSAGE:
        case A11Y_NSAX_RELATION_ERROR_FOR:
            return @"AXErrorMessageElements";
        case A11Y_NSAX_RELATION_ACTIVE_DESCENDANT:
            return @"AXActiveDescendant";
        default:
            return nil;
    }
}

static unsigned int a11y_nsax_attribute_operand(NSString *attribute) {
    if (attribute == nil) {
        return 0u;
    }
    if ([attribute isEqualToString:@"AXRole"]) {
        return A11Y_NSAX_ATTRIBUTE_ROLE;
    }
    if ([attribute isEqualToString:@"AXTitle"]) {
        return A11Y_NSAX_ATTRIBUTE_TITLE;
    }
    if ([attribute isEqualToString:@"AXLabel"]) {
        return A11Y_NSAX_ATTRIBUTE_LABEL;
    }
    if ([attribute isEqualToString:@"AXDescription"]) {
        return A11Y_NSAX_ATTRIBUTE_DESCRIPTION;
    }
    if ([attribute isEqualToString:@"AXHelp"]) {
        return A11Y_NSAX_ATTRIBUTE_HELP;
    }
    if ([attribute isEqualToString:@"AXPlaceholderValue"]) {
        return A11Y_NSAX_ATTRIBUTE_PLACEHOLDER;
    }
    if ([attribute isEqualToString:@"AXValue"]) {
        return A11Y_NSAX_ATTRIBUTE_VALUE_TEXT;
    }
    if ([attribute isEqualToString:@"AXMenuItemCmdChar"] ||
        [attribute isEqualToString:@"AXAccessKey"]) {
        return A11Y_NSAX_ATTRIBUTE_KEYBOARD_SHORTCUT;
    }
    if ([attribute isEqualToString:@"AXLanguage"] ||
        [attribute isEqualToString:@"AXLocale"]) {
        return A11Y_NSAX_ATTRIBUTE_LOCALE;
    }
    if ([attribute isEqualToString:@"AXOrientation"]) {
        return A11Y_NSAX_ATTRIBUTE_ORIENTATION;
    }
    if ([attribute isEqualToString:@"AXARIAPosInSet"]) {
        return A11Y_NSAX_ATTRIBUTE_POSITION_IN_SET;
    }
    if ([attribute isEqualToString:@"AXARIASetSize"]) {
        return A11Y_NSAX_ATTRIBUTE_SIZE_OF_SET;
    }
    if ([attribute isEqualToString:@"AXDisclosureLevel"]) {
        return A11Y_NSAX_ATTRIBUTE_HIERARCHICAL_LEVEL;
    }
    if ([attribute isEqualToString:@"AXHeadingLevel"]) {
        return A11Y_NSAX_ATTRIBUTE_HEADING_LEVEL;
    }
    if ([attribute isEqualToString:@"AXLandmarkType"]) {
        return A11Y_NSAX_ATTRIBUTE_LANDMARK;
    }
    if ([attribute isEqualToString:@"AXIdentifier"]) {
        return A11Y_NSAX_ATTRIBUTE_IDENTIFIER;
    }
    if ([attribute isEqualToString:@"AXFrame"]) {
        return A11Y_NSAX_ATTRIBUTE_FRAME;
    }
    if ([attribute isEqualToString:@"AXEnabled"]) {
        return A11Y_NSAX_ATTRIBUTE_ENABLED;
    }
    if ([attribute isEqualToString:@"AXFocused"]) {
        return A11Y_NSAX_ATTRIBUTE_FOCUSED;
    }
    if ([attribute isEqualToString:@"AXSelected"]) {
        return A11Y_NSAX_ATTRIBUTE_SELECTED;
    }
    if ([attribute isEqualToString:@"AXRequired"]) {
        return A11Y_NSAX_ATTRIBUTE_REQUIRED;
    }
    if ([attribute isEqualToString:@"AXModal"]) {
        return A11Y_NSAX_ATTRIBUTE_MODAL;
    }
    if ([attribute isEqualToString:@"AXTitleUIElement"]) {
        return A11Y_NSAX_RELATION_LABELLED_BY;
    }
    if ([attribute isEqualToString:@"AXServesAsTitleForUIElements"]) {
        return A11Y_NSAX_RELATION_LABEL_FOR;
    }
    if ([attribute isEqualToString:@"AXLinkedUIElements"]) {
        return A11Y_NSAX_RELATION_CONTROLLED_BY;
    }
    if ([attribute isEqualToString:@"AXSharedFocusElements"]) {
        return A11Y_NSAX_RELATION_MEMBER_OF;
    }
    if ([attribute isEqualToString:@"AXDetailsElements"]) {
        return A11Y_NSAX_RELATION_DETAILS;
    }
    if ([attribute isEqualToString:@"AXErrorMessageElements"]) {
        return A11Y_NSAX_RELATION_ERROR_MESSAGE;
    }
    if ([attribute isEqualToString:@"AXActiveDescendant"]) {
        return A11Y_NSAX_RELATION_ACTIVE_DESCENDANT;
    }
    return 0u;
}

static NSString *a11y_nsax_action_name(unsigned int action) {
    switch (action) {
        case A11Y_NSAX_ACTION_PRESS:
        case A11Y_NSAX_ACTION_ACTIVATE:
        case A11Y_NSAX_ACTION_TOGGLE:
            return @"AXPress";
        case A11Y_NSAX_ACTION_EXPAND:
            return @"AXExpand";
        case A11Y_NSAX_ACTION_COLLAPSE:
            return @"AXCollapse";
        case A11Y_NSAX_ACTION_SHOW_MENU:
            return @"AXShowMenu";
        case A11Y_NSAX_ACTION_DISMISS:
            return @"AXCancel";
        case A11Y_NSAX_ACTION_INCREMENT:
            return @"AXIncrement";
        case A11Y_NSAX_ACTION_DECREMENT:
            return @"AXDecrement";
        case A11Y_NSAX_ACTION_SELECT_ITEM:
            return @"AXPick";
        case A11Y_NSAX_ACTION_SCROLL_INTO_VIEW:
            return @"AXScrollToVisible";
        case A11Y_NSAX_ACTION_SET_FOCUS:
            return @"AXRaise";
        case A11Y_NSAX_ACTION_OPEN:
            return @"AXConfirm";
        case A11Y_NSAX_ACTION_CLOSE:
            return @"AXClose";
        default:
            return nil;
    }
}

static unsigned int a11y_nsax_action_operand(NSString *action) {
    if (action == nil) {
        return 0u;
    }
    if ([action isEqualToString:@"AXPress"]) {
        return A11Y_NSAX_ACTION_PRESS;
    }
    if ([action isEqualToString:@"AXExpand"]) {
        return A11Y_NSAX_ACTION_EXPAND;
    }
    if ([action isEqualToString:@"AXCollapse"]) {
        return A11Y_NSAX_ACTION_COLLAPSE;
    }
    if ([action isEqualToString:@"AXShowMenu"]) {
        return A11Y_NSAX_ACTION_SHOW_MENU;
    }
    if ([action isEqualToString:@"AXCancel"]) {
        return A11Y_NSAX_ACTION_DISMISS;
    }
    if ([action isEqualToString:@"AXIncrement"]) {
        return A11Y_NSAX_ACTION_INCREMENT;
    }
    if ([action isEqualToString:@"AXDecrement"]) {
        return A11Y_NSAX_ACTION_DECREMENT;
    }
    if ([action isEqualToString:@"AXPick"]) {
        return A11Y_NSAX_ACTION_SELECT_ITEM;
    }
    if ([action isEqualToString:@"AXScrollToVisible"]) {
        return A11Y_NSAX_ACTION_SCROLL_INTO_VIEW;
    }
    if ([action isEqualToString:@"AXRaise"]) {
        return A11Y_NSAX_ACTION_SET_FOCUS;
    }
    if ([action isEqualToString:@"AXConfirm"]) {
        return A11Y_NSAX_ACTION_OPEN;
    }
    if ([action isEqualToString:@"AXClose"]) {
        return A11Y_NSAX_ACTION_CLOSE;
    }
    return 0u;
}

static NSString *a11y_nsax_notification_name(unsigned int notification) {
    switch (notification) {
        case A11Y_NSAX_NOTIFICATION_FOCUSED_UI_ELEMENT_CHANGED:
            return @"AXFocusedUIElementChanged";
        case A11Y_NSAX_NOTIFICATION_TITLE_CHANGED:
            return @"AXTitleChanged";
        case A11Y_NSAX_NOTIFICATION_VALUE_CHANGED:
            return @"AXValueChanged";
        case A11Y_NSAX_NOTIFICATION_SELECTED_CHILDREN_CHANGED:
            return @"AXSelectedChildrenChanged";
        case A11Y_NSAX_NOTIFICATION_SELECTED_TEXT_CHANGED:
            return @"AXSelectedTextChanged";
        case A11Y_NSAX_NOTIFICATION_ROW_COUNT_CHANGED:
            return @"AXRowCountChanged";
        case A11Y_NSAX_NOTIFICATION_LAYOUT_CHANGED:
            return @"AXLayoutChanged";
        case A11Y_NSAX_NOTIFICATION_UI_ELEMENT_DESTROYED:
            return @"AXUIElementDestroyed";
        case A11Y_NSAX_NOTIFICATION_WINDOW_CREATED:
            return @"AXWindowCreated";
        case A11Y_NSAX_NOTIFICATION_WINDOW_MOVED:
            return @"AXWindowMoved";
        case A11Y_NSAX_NOTIFICATION_WINDOW_RESIZED:
            return @"AXWindowResized";
        case A11Y_NSAX_NOTIFICATION_MAIN_WINDOW_CHANGED:
            return @"AXMainWindowChanged";
        case A11Y_NSAX_NOTIFICATION_ANNOUNCEMENT_REQUESTED:
            return @"AXAnnouncementRequested";
        case A11Y_NSAX_NOTIFICATION_LIVE_REGION_CHANGED:
            return @"AXLiveRegionChanged";
        default:
            return nil;
    }
}

static unsigned int a11y_nsax_notification_operand(NSString *notification) {
    if (notification == nil) {
        return 0u;
    }

    for (unsigned int code = A11Y_NSAX_NOTIFICATION_FOCUSED_UI_ELEMENT_CHANGED;
         code <= A11Y_NSAX_NOTIFICATION_LIVE_REGION_CHANGED;
         code++) {
        NSString *name = a11y_nsax_notification_name(code);
        if (name != nil && [notification isEqualToString:name]) {
            return code;
        }
    }

    return 0u;
}

static NSString *a11y_nsax_role_name(unsigned int role) {
    switch (role) {
        case 1u:
            return @"AXApplication";
        case 2u:
            return @"AXWindow";
        case 3u:
            return @"AXDialog";
        case 4u:
            return @"AXGroup";
        case 5u:
            return @"AXButton";
        case 6u:
            return @"AXCheckBox";
        case 7u:
            return @"AXRadioButton";
        case 8u:
            return @"AXComboBox";
        case 9u:
            return @"AXList";
        case 10u:
            return @"AXRow";
        case 11u:
            return @"AXOutline";
        case 12u:
            return @"AXTable";
        case 13u:
            return @"AXCell";
        case 14u:
            return @"AXTabGroup";
        case 15u:
            return @"AXMenuBar";
        case 16u:
            return @"AXMenu";
        case 17u:
            return @"AXMenuItem";
        case 18u:
            return @"AXToolbar";
        case 19u:
            return @"AXStaticText";
        case 20u:
            return @"AXTextField";
        case 21u:
            return @"AXSecureTextField";
        case 22u:
            return @"AXSlider";
        case 23u:
            return @"AXIncrementor";
        case 24u:
            return @"AXProgressIndicator";
        case 25u:
            return @"AXScrollBar";
        case 26u:
            return @"AXLink";
        case 27u:
            return @"AXImage";
        case 28u:
            return @"AXHeading";
        case 29u:
            return @"AXSplitter";
        case 30u:
            return @"AXValueIndicator";
        case 31u:
            return @"AXHelpTag";
        case 32u:
            return @"AXDocument";
        case 33u:
            return @"AXColumn";
        default:
            return @"AXUnknown";
    }
}

static int32_t a11y_nsax_decode_i32(unsigned int value) {
    return (int32_t)(uint32_t)value;
}

@interface A11yNSAXElement : NSAccessibilityElement {
@private
    unsigned long long a11y_session;
    unsigned long long a11y_node;
    a11y_nsax_callback a11y_callback;
    a11y_nsax_value_callback a11y_value_callback;
    a11y_nsax_object_callback a11y_object_callback;
    void *a11y_context;
    id a11y_attached_parent;
    id a11y_attached_window;
}
- (void)a11yAttachToParent:(id)parent window:(id)window;
- (void)a11ySetWindow:(id)window;
- (BOOL)a11yScreenFrame:(NSRect *)frame;
- (id)initWithSession:(unsigned long long)session
                 node:(unsigned long long)node
             callback:(a11y_nsax_callback)callback
        valueCallback:(a11y_nsax_value_callback)valueCallback
       objectCallback:(a11y_nsax_object_callback)objectCallback
              context:(void *)context;
- (int)a11yDispatchSelector:(unsigned int)selector;
- (int)a11yDispatchSelector:(unsigned int)selector
                    operand:(unsigned int)operand;
- (id)a11yCopyValueForSelector:(unsigned int)selector
                       operand:(unsigned int)operand;
- (id)a11yCreateElementForNode:(unsigned long long)node;
- (NSArray *)a11yCopyObjectsForSelector:(unsigned int)selector
                                operand:(unsigned int)operand;
- (NSArray *)a11yCopyObjectsForSelector:(unsigned int)selector
                                operand:(unsigned int)operand
                                  pointX:(long long)pointX
                                  pointY:(long long)pointY;
- (unsigned long long)a11ySession;
- (unsigned long long)a11yNode;
- (BOOL)a11yText:(NSString **)text caret:(NSInteger *)caret selection:(NSRange *)selection;
- (BOOL)a11yScreenRect:(NSRect)local into:(NSRect *)frame;
- (NSUInteger)a11yLineStarts:(NSUInteger *)starts frames:(NSRect *)frames;
@end

@interface A11yNSAXHostView : NSView {
@private
    A11yNSAXElement *a11y_root;
}
- (id)initWithFrame:(NSRect)frame root:(A11yNSAXElement *)root;
@end

/* One element object per node for a session's life. A client holds on to the
   elements it was handed and asks them later; an element made afresh for
   each reply is gone by then, and the client is left holding nothing. */
static NSMutableDictionary *a11y_nsax_elements = nil;

static NSString *a11y_nsax_element_key(unsigned long long session,
                                       unsigned long long node) {
    return [NSString stringWithFormat:@"%llu:%llu", session, node];
}

@interface A11yNSAXProcessRootHost : NSObject {
@private
    NSWindow *a11y_window;
    A11yNSAXHostView *a11y_view;
    A11yNSAXElement *a11y_root;
}
- (id)initWithRoot:(A11yNSAXElement *)root;
- (int)a11yPostNotificationCode:(unsigned int)notification;
- (int)a11yAttachToWindow:(NSWindow *)window;
- (int)a11yAttachNode:(unsigned long long)node toWindow:(NSWindow *)window;
- (int)a11yPostNotificationCode:(unsigned int)notification forNode:(unsigned long long)node;
@end

/* The line, counted from 0, that the UTF-16 offset Index falls on: lines
   are the runs between line breaks. Past the end, the last line. */
static NSUInteger a11y_nsax_line_of(NSString *text, NSUInteger index) {
    NSUInteger length = [text length];
    NSUInteger start = 0;
    NSUInteger line = 0;
    while (start < length) {
        NSRange run = [text lineRangeForRange:NSMakeRange(start, 0)];
        if (index < run.location + run.length) {
            return line;
        }
        start = run.location + run.length;
        if (start < length) {
            ++line;
        }
    }
    return line;
}

/* Range, cut to a text Length code units long. */
static NSRange a11y_nsax_clamp_range(NSRange range, NSUInteger length) {
    NSUInteger first = range.location < length ? range.location : length;
    NSUInteger room = length - first;
    return NSMakeRange(first, range.length < room ? range.length : room);
}

@implementation A11yNSAXElement
- (id)initWithSession:(unsigned long long)session
                 node:(unsigned long long)node
             callback:(a11y_nsax_callback)callback
        valueCallback:(a11y_nsax_value_callback)valueCallback
       objectCallback:(a11y_nsax_object_callback)objectCallback
              context:(void *)context {
    self = [super init];
    if (self != nil) {
        a11y_session = session;
        a11y_node = node;
        a11y_callback = callback;
        a11y_value_callback = valueCallback;
        a11y_object_callback = objectCallback;
        a11y_context = context;
    }
    return self;
}

- (int)a11yDispatchSelector:(unsigned int)selector {
    return [self a11yDispatchSelector:selector operand:0u];
}

- (int)a11yDispatchSelector:(unsigned int)selector
                    operand:(unsigned int)operand {
    if (a11y_callback == 0) {
        return 0;
    }
    return a11y_callback(a11y_session,
                         a11y_node,
                         selector,
                         operand,
                         a11y_context);
}

- (id)a11yCopyValueForSelector:(unsigned int)selector
                       operand:(unsigned int)operand {
    unsigned int value_kind = A11Y_NSAX_VALUE_NONE;
    unsigned int items[128];
    unsigned long long item_count = 0;
    char utf8[A11Y_NSAX_MAX_UTF8_BYTES + 1u];
    unsigned long long utf8_used = 0;

    if (a11y_value_callback == 0) {
        return nil;
    }

    memset(items, 0, sizeof(items));
    memset(utf8, 0, sizeof(utf8));

    if (a11y_value_callback(a11y_session,
                            a11y_node,
                            selector,
                            operand,
                            &value_kind,
                            items,
                            128u,
                            &item_count,
                            utf8,
                            A11Y_NSAX_MAX_UTF8_BYTES,
                            &utf8_used,
                            a11y_context) == 0) {
        return nil;
    }

    if (item_count > 128u || utf8_used > A11Y_NSAX_MAX_UTF8_BYTES) {
        return nil;
    }

    switch (value_kind) {
        case A11Y_NSAX_VALUE_ATTRIBUTE_ARRAY: {
            NSMutableArray *array =
                [[NSMutableArray alloc] initWithCapacity:(NSUInteger)item_count];
            for (unsigned long long index = 0; index < item_count; ++index) {
                NSString *name = a11y_nsax_attribute_name(items[index]);
                if (name != nil) {
                    [array addObject:name];
                }
            }
            return [array autorelease];
        }
        case A11Y_NSAX_VALUE_ACTION_ARRAY: {
            NSMutableArray *array =
                [[NSMutableArray alloc] initWithCapacity:(NSUInteger)item_count];
            for (unsigned long long index = 0; index < item_count; ++index) {
                NSString *name = a11y_nsax_action_name(items[index]);
                if (name != nil) {
                    [array addObject:name];
                }
            }
            return [array autorelease];
        }
        case A11Y_NSAX_VALUE_UTF8_STRING:
            return [[[NSString alloc] initWithBytes:utf8
                                             length:(NSUInteger)utf8_used
                                           encoding:NSUTF8StringEncoding]
                    autorelease];
        case A11Y_NSAX_VALUE_BOOLEAN:
            return [NSNumber numberWithBool:(utf8_used != 0u)];
        case A11Y_NSAX_VALUE_INTEGER:
            return [NSNumber numberWithLongLong:(long long)utf8_used];
        case A11Y_NSAX_VALUE_ROLE:
            return a11y_nsax_role_name((unsigned int)utf8_used);
        case A11Y_NSAX_VALUE_RECTANGLE:
            if (item_count < 4u) {
                return nil;
            }
            return [NSValue valueWithRect:
                NSMakeRect((CGFloat)a11y_nsax_decode_i32(items[0]),
                           (CGFloat)a11y_nsax_decode_i32(items[1]),
                           (CGFloat)a11y_nsax_decode_i32(items[2]),
                           (CGFloat)a11y_nsax_decode_i32(items[3]))];
        default:
            return nil;
    }
}

/* The text a node shows, if it has any: the string, the caret (-1 for
   none) and the selected run, in UTF-16 code units and within the string. */
/* The node's lines: their first UTF-16 code units in Starts and their
   frames in screen coordinates in Frames, each room for
   A11Y_NSAX_MAX_LINES. Answers how many; 0 is one line, the node's frame. */
- (NSUInteger)a11yLineStarts:(NSUInteger *)starts frames:(NSRect *)frames {
    unsigned int value_kind = A11Y_NSAX_VALUE_NONE;
    unsigned int *items;
    unsigned long long item_count = 0;
    unsigned long long capacity = 1u + 5u * A11Y_NSAX_MAX_LINES;
    char utf8[1];
    unsigned long long utf8_used = 0;
    NSUInteger count;
    NSUInteger index;

    if (a11y_value_callback == 0) {
        return 0;
    }
    items = (unsigned int *)calloc((size_t)capacity, sizeof(unsigned int));
    if (items == 0) {
        return 0;
    }
    if (a11y_value_callback(a11y_session, a11y_node, A11Y_NSAX_SELECTOR_LINES, 0u,
                            &value_kind, items, capacity, &item_count,
                            utf8, 0u, &utf8_used, a11y_context) == 0
        || value_kind != A11Y_NSAX_VALUE_LINES || item_count < 1u) {
        free(items);
        return 0;
    }
    count = items[0];
    if (count > A11Y_NSAX_MAX_LINES || item_count < 1u + 5u * (unsigned long long)count) {
        free(items);
        return 0;
    }
    for (index = 0; index < count; ++index) {
        NSRect local = NSMakeRect((CGFloat)items[2 + 5 * index], (CGFloat)items[3 + 5 * index],
                                  (CGFloat)items[4 + 5 * index], (CGFloat)items[5 + 5 * index]);
        starts[index] = items[1 + 5 * index];
        if (![self a11yScreenRect:local into:&frames[index]]) {
            free(items);
            return 0;
        }
    }
    free(items);
    return count;
}

/* The line of Count lines starting at Starts that UTF-16 offset Index
   falls on: the last for one past the end. */
static NSUInteger a11y_nsax_line_in(const NSUInteger *starts, NSUInteger count, NSUInteger index) {
    NSUInteger line = 0;
    NSUInteger probe;
    for (probe = 1; probe < count; ++probe) {
        if (starts[probe] > index) {
            break;
        }
        line = probe;
    }
    return line;
}

- (BOOL)a11yText:(NSString **)text caret:(NSInteger *)caret selection:(NSRange *)selection {
    unsigned int value_kind = A11Y_NSAX_VALUE_NONE;
    unsigned int items[128];
    unsigned long long item_count = 0;
    char *utf8;
    unsigned long long utf8_used = 0;
    NSString *string;
    NSUInteger length;
    NSUInteger first;
    NSUInteger last;

    if (a11y_value_callback == 0) {
        return NO;
    }
    utf8 = (char *)malloc(A11Y_NSAX_MAX_UTF8_BYTES + 1u);
    if (utf8 == 0) {
        return NO;
    }
    memset(items, 0, sizeof(items));
    if (a11y_value_callback(a11y_session, a11y_node, A11Y_NSAX_SELECTOR_TEXT_STATE, 0u,
                            &value_kind, items, 128u, &item_count,
                            utf8, A11Y_NSAX_MAX_UTF8_BYTES, &utf8_used, a11y_context) == 0
        || value_kind != A11Y_NSAX_VALUE_TEXT || item_count < 3u
        || utf8_used > A11Y_NSAX_MAX_UTF8_BYTES) {
        free(utf8);
        return NO;
    }
    string = [[[NSString alloc] initWithBytes:utf8
                                       length:(NSUInteger)utf8_used
                                     encoding:NSUTF8StringEncoding] autorelease];
    free(utf8);
    if (string == nil) {
        return NO;
    }
    length = [string length];
    first = items[1] < length ? items[1] : length;
    last = items[2] < length ? items[2] : length;
    if (last < first) {
        last = first;
    }
    if (text != 0) {
        *text = string;
    }
    if (caret != 0) {
        *caret = (items[0] == 0u || items[0] - 1u > length) ? -1 : (NSInteger)(items[0] - 1u);
    }
    if (selection != 0) {
        *selection = NSMakeRange(first, last - first);
    }
    return YES;
}

- (id)a11yCreateElementForNode:(unsigned long long)node {
    NSString *key;
    A11yNSAXElement *element;

    if (node == 0u || a11y_callback == 0) {
        return nil;
    }

    if (a11y_nsax_elements == nil) {
        a11y_nsax_elements = [[NSMutableDictionary alloc] init];
    }
    key = a11y_nsax_element_key(a11y_session, node);
    element = [a11y_nsax_elements objectForKey:key];
    if (element == nil) {
        element = [[A11yNSAXElement alloc] initWithSession:a11y_session
                                                      node:node
                                                  callback:a11y_callback
                                             valueCallback:a11y_value_callback
                                            objectCallback:a11y_object_callback
                                                   context:a11y_context];
        if (element == nil) {
            return nil;
        }
        [a11y_nsax_elements setObject:element forKey:key];
        [element release];
    }
    /* An element is in the window of the element that named it. */
    if (a11y_attached_window != nil) {
        [element a11ySetWindow:a11y_attached_window];
    }
    return element;
}

- (void)a11ySetWindow:(id)window {
    a11y_attached_window = window;
}

/* The element's frame in the window's client area, as the tree has it (top
   left origin, in the window's pixels), made into Cocoa screen coordinates
   (points, bottom left origin), which is what AXPosition and AXSize are in. */
- (BOOL)a11yScreenFrame:(NSRect *)frame {
    id value;

    if (a11y_attached_window == nil
        || ![a11y_attached_window isKindOfClass:[NSWindow class]]) {
        return NO;
    }
    value = [self a11yCopyValueForSelector:A11Y_NSAX_SELECTOR_ATTRIBUTE_VALUE
                                   operand:A11Y_NSAX_ATTRIBUTE_FRAME];
    if (![value isKindOfClass:[NSValue class]]) {
        return NO;
    }
    return [self a11yScreenRect:[(NSValue *)value rectValue] into:frame];
}

/* A rectangle in the window's client area (top left origin, in the
   window's pixels), in Cocoa screen coordinates. */
- (BOOL)a11yScreenRect:(NSRect)local into:(NSRect *)frame {
    NSWindow *window;
    NSRect content;
    CGFloat scale;

    if (a11y_attached_window == nil
        || ![a11y_attached_window isKindOfClass:[NSWindow class]]) {
        return NO;
    }
    window = (NSWindow *)a11y_attached_window;
    scale = [window backingScaleFactor];
    if (scale <= 0.0) {
        scale = 1.0;
    }
    content = [window contentRectForFrameRect:[window frame]];
    frame->size.width = local.size.width / scale;
    frame->size.height = local.size.height / scale;
    frame->origin.x = content.origin.x + local.origin.x / scale;
    frame->origin.y = content.origin.y + content.size.height
        - (local.origin.y + local.size.height) / scale;
    return YES;
}

/* The root of a tree shown in an application's window answers that window's
   content view as its parent and the window as its window, which the tree
   itself does not know. */
- (void)a11yAttachToParent:(id)parent window:(id)window {
    a11y_attached_parent = parent;
    a11y_attached_window = window;
}

- (NSArray *)a11yCopyObjectsForSelector:(unsigned int)selector
                                operand:(unsigned int)operand {
    return [self a11yCopyObjectsForSelector:selector
                                    operand:operand
                                      pointX:0
                                      pointY:0];
}

- (NSArray *)a11yCopyObjectsForSelector:(unsigned int)selector
                                operand:(unsigned int)operand
                                  pointX:(long long)pointX
                                  pointY:(long long)pointY {
    unsigned long long items[128];
    unsigned long long item_count = 0;

    if (a11y_object_callback == 0) {
        return nil;
    }

    memset(items, 0, sizeof(items));

    if (a11y_object_callback(a11y_session,
                             a11y_node,
                             selector,
                             operand,
                             pointX,
                             pointY,
                             items,
                             128u,
                             &item_count,
                             a11y_context) == 0) {
        return nil;
    }
    if (item_count > 128u) {
        return nil;
    }

    NSMutableArray *array =
        [[NSMutableArray alloc] initWithCapacity:(NSUInteger)item_count];
    for (unsigned long long index = 0; index < item_count; ++index) {
        id element = [self a11yCreateElementForNode:items[index]];
        if (element != nil) {
            [array addObject:element];
        }
    }
    return [array autorelease];
}

- (unsigned long long)a11ySession {
    return a11y_session;
}

- (unsigned long long)a11yNode {
    return a11y_node;
}

- (NSArray *)accessibilityAttributeNames {
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_ATTRIBUTE_NAMES];
    id value = [self a11yCopyValueForSelector:A11Y_NSAX_SELECTOR_ATTRIBUTE_NAMES
                                      operand:0u];
    NSArray *names = [value isKindOfClass:[NSArray class]] ? value : [NSArray array];
    BOOL has_text = [self a11yText:0 caret:0 selection:0];
    /* In a window, an element also has a place on the screen, a window and
       a parent, answered here rather than by the tree; an element with text
       has the text attributes VoiceOver reads it by. */
    BOOL has_range = [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_RANGE_PRESENT] != 0;
    if (a11y_attached_window != nil || has_text || has_range) {
        NSMutableArray *all = [NSMutableArray arrayWithArray:names];
        NSMutableArray *more = [NSMutableArray array];
        if (a11y_attached_window != nil) {
            [more addObjectsFromArray:[NSArray arrayWithObjects:@"AXPosition", @"AXSize", @"AXWindow",
                                                                @"AXTopLevelUIElement", @"AXParent", nil]];
        }
        if (has_range) {
            [more addObjectsFromArray:@[@"AXValue", @"AXMinValue", @"AXMaxValue"]];
        }
        if (has_text) {
            [more addObjectsFromArray:[NSArray arrayWithObjects:@"AXValue", @"AXNumberOfCharacters",
                                                                @"AXSelectedText", @"AXSelectedTextRange",
                                                                @"AXSelectedTextRanges",
                                                                @"AXVisibleCharacterRange",
                                                                @"AXInsertionPointLineNumber", nil]];
        }
        for (NSString *name in more) {
            if (![all containsObject:name]) {
                [all addObject:name];
            }
        }
        return all;
    }
    return names;
}

- (id)accessibilityAttributeValue:(NSString *)attribute {
    unsigned int operand;
    if ([self a11yDispatchSelector:A11Y_NSAX_SELECTOR_RANGE_PRESENT]) {
        if ([attribute isEqualToString:@"AXValue"])
            return @([self a11yDispatchSelector:A11Y_NSAX_SELECTOR_RANGE_CURRENT]);
        if ([attribute isEqualToString:@"AXMinValue"])
            return @([self a11yDispatchSelector:A11Y_NSAX_SELECTOR_RANGE_MIN]);
        if ([attribute isEqualToString:@"AXMaxValue"])
            return @([self a11yDispatchSelector:A11Y_NSAX_SELECTOR_RANGE_MAX]);
    }
    NSString *text = nil;
    NSInteger caret = -1;
    NSRange selection = NSMakeRange(0, 0);
    if (([attribute isEqualToString:@"AXValue"]
         || [attribute isEqualToString:@"AXNumberOfCharacters"]
         || [attribute isEqualToString:@"AXSelectedText"]
         || [attribute isEqualToString:@"AXSelectedTextRange"]
         || [attribute isEqualToString:@"AXSelectedTextRanges"]
         || [attribute isEqualToString:@"AXVisibleCharacterRange"]
         || [attribute isEqualToString:@"AXInsertionPointLineNumber"])
        && [self a11yText:&text caret:&caret selection:&selection]) {
        NSRange shown = selection;
        if (shown.length == 0 && caret >= 0) {
            shown = NSMakeRange((NSUInteger)caret, 0);
        }
        if ([attribute isEqualToString:@"AXValue"]) {
            return text;
        } else if ([attribute isEqualToString:@"AXNumberOfCharacters"]) {
            return [NSNumber numberWithUnsignedInteger:[text length]];
        } else if ([attribute isEqualToString:@"AXSelectedText"]) {
            return [text substringWithRange:selection];
        } else if ([attribute isEqualToString:@"AXSelectedTextRange"]) {
            return [NSValue valueWithRange:shown];
        } else if ([attribute isEqualToString:@"AXSelectedTextRanges"]) {
            return [NSArray arrayWithObject:[NSValue valueWithRange:shown]];
        } else if ([attribute isEqualToString:@"AXVisibleCharacterRange"]) {
            return [NSValue valueWithRange:NSMakeRange(0, [text length])];
        }
        {
            NSUInteger starts[A11Y_NSAX_MAX_LINES];
            NSRect frames[A11Y_NSAX_MAX_LINES];
            NSUInteger lines = [self a11yLineStarts:starts frames:frames];
            if (lines > 0) {
                return [NSNumber numberWithUnsignedInteger:a11y_nsax_line_in(starts, lines, shown.location)];
            }
        }
        return [NSNumber numberWithUnsignedInteger:
            a11y_nsax_line_of(text, shown.location)];
    }
    if (a11y_attached_parent != nil && [attribute isEqualToString:@"AXParent"]) {
        return a11y_attached_parent;
    }
    if (a11y_attached_window != nil
        && ([attribute isEqualToString:@"AXWindow"]
            || [attribute isEqualToString:@"AXTopLevelUIElement"])) {
        return a11y_attached_window;
    }
    if (a11y_attached_window != nil
        && ([attribute isEqualToString:@"AXPosition"]
            || [attribute isEqualToString:@"AXSize"]
            || [attribute isEqualToString:@"AXFrame"])) {
        NSRect screen;
        if ([self a11yScreenFrame:&screen]) {
            if ([attribute isEqualToString:@"AXPosition"]) {
                return [NSValue valueWithPoint:screen.origin];
            } else if ([attribute isEqualToString:@"AXSize"]) {
                return [NSValue valueWithSize:screen.size];
            }
            return [NSValue valueWithRect:screen];
        }
    }
    operand = a11y_nsax_attribute_operand(attribute);
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_ATTRIBUTE_VALUE
                       operand:operand];
    if (operand >= 1000u) {
        NSArray *items =
            [self a11yCopyObjectsForSelector:A11Y_NSAX_SELECTOR_ATTRIBUTE_VALUE
                                     operand:operand];
        return items != nil ? items : [NSArray array];
    }
    return [self a11yCopyValueForSelector:A11Y_NSAX_SELECTOR_ATTRIBUTE_VALUE
                                  operand:operand];
}

- (BOOL)accessibilityIsAttributeSettable:(NSString *)attribute {
    if ([attribute isEqualToString:@"AXValue"] && [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_RANGE_PRESENT])
        return [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_RANGE_WRITABLE] != 0;
    if ([attribute isEqualToString:@"AXSelectedTextRange"]
        || [attribute isEqualToString:@"AXSelectedTextRanges"]) {
        return [self a11yText:0 caret:0 selection:0];
    }
    return [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_IS_ATTRIBUTE_SETTABLE
                              operand:a11y_nsax_attribute_operand(attribute)]
        != 0;
}

- (void)accessibilitySetValue:(id)value forAttribute:(NSString *)attribute {
    if ([attribute isEqualToString:@"AXValue"] && [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_RANGE_PRESENT]) {
        if ([value isKindOfClass:[NSNumber class]]) {
            double x = [value doubleValue];
            if (x >= 0 && x <= 2147483647 && (unsigned int)x == x)
                [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_RANGE_SET operand:(unsigned int)x];
        }
        return;
    }
    id range_value = value;
    if ([attribute isEqualToString:@"AXSelectedTextRanges"] && [value isKindOfClass:[NSArray class]]) {
        range_value = [(NSArray *)value count] > 0 ? [(NSArray *)value objectAtIndex:0] : nil;
    }
    if (([attribute isEqualToString:@"AXSelectedTextRange"]
         || [attribute isEqualToString:@"AXSelectedTextRanges"])
        && [range_value isKindOfClass:[NSValue class]]) {
        NSRange range = [(NSValue *)range_value rangeValue];
        NSUInteger end = range.location + range.length;
        if (range.location <= 0xFFFFFFFFu && end >= range.location && end <= 0xFFFFFFFFu
            && [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_SELECT_TEXT_FIRST
                                  operand:(unsigned int)range.location] != 0) {
            [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_SELECT_TEXT_LAST
                               operand:(unsigned int)end];
        }
        return;
    }
    (void)value;
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_SET_VALUE
                       operand:a11y_nsax_attribute_operand(attribute)];
}

- (NSArray *)accessibilityParameterizedAttributeNames {
    if (![self a11yText:0 caret:0 selection:0]) {
        return [NSArray array];
    }
    return [NSArray arrayWithObjects:@"AXStringForRange", @"AXAttributedStringForRange",
                                     @"AXLineForIndex", @"AXRangeForLine", @"AXRangeForIndex",
                                     @"AXStyleRangeForIndex", @"AXBoundsForRange",
                                     @"AXRangeForPosition", nil];
}

/* A node's text by range, line and index: its lines are those the
   application laid it out in, each in its own frame; without them, the runs
   between its line breaks, every range within the node's own frame. */
- (id)accessibilityAttributeValue:(NSString *)attribute forParameter:(id)parameter {
    NSString *text = nil;
    NSUInteger length;
    NSUInteger starts[A11Y_NSAX_MAX_LINES];
    NSRect frames[A11Y_NSAX_MAX_LINES];
    NSUInteger lines;

    if (![self a11yText:&text caret:0 selection:0]) {
        return nil;
    }
    length = [text length];
    lines = [self a11yLineStarts:starts frames:frames];
    if (lines > 0) {
        if ([attribute isEqualToString:@"AXBoundsForRange"] && [parameter isKindOfClass:[NSValue class]]) {
            NSRange range = a11y_nsax_clamp_range([(NSValue *)parameter rangeValue], length);
            NSUInteger from = a11y_nsax_line_in(starts, lines, range.location);
            NSUInteger to = range.length > 0
                ? a11y_nsax_line_in(starts, lines, range.location + range.length - 1) : from;
            NSRect bounds = frames[from];
            NSUInteger line;
            for (line = from + 1; line <= to; ++line) {
                bounds = NSUnionRect(bounds, frames[line]);
            }
            return [NSValue valueWithRect:bounds];
        }
        if ([attribute isEqualToString:@"AXLineForIndex"] && [parameter isKindOfClass:[NSNumber class]]) {
            return [NSNumber numberWithUnsignedInteger:
                a11y_nsax_line_in(starts, lines, [(NSNumber *)parameter unsignedIntegerValue])];
        }
        if ([attribute isEqualToString:@"AXRangeForLine"] && [parameter isKindOfClass:[NSNumber class]]) {
            NSUInteger wanted = [(NSNumber *)parameter unsignedIntegerValue];
            NSUInteger first, last;
            if (wanted >= lines) {
                return [NSValue valueWithRange:NSMakeRange(length, 0)];
            }
            first = starts[wanted] < length ? starts[wanted] : length;
            last = wanted + 1 < lines && starts[wanted + 1] < length ? starts[wanted + 1] : length;
            return [NSValue valueWithRange:NSMakeRange(first, last > first ? last - first : 0)];
        }
        if ([attribute isEqualToString:@"AXRangeForPosition"] && [parameter isKindOfClass:[NSValue class]]) {
            NSPoint point = [(NSValue *)parameter pointValue];
            NSUInteger line;
            for (line = 0; line < lines; ++line) {
                if (NSPointInRect(point, frames[line]) && starts[line] < length) {
                    return [NSValue valueWithRange:[text rangeOfComposedCharacterSequenceAtIndex:starts[line]]];
                }
            }
            return [NSValue valueWithRange:NSMakeRange(0, 0)];
        }
    }
    if ([attribute isEqualToString:@"AXStringForRange"]
        || [attribute isEqualToString:@"AXAttributedStringForRange"]
        || [attribute isEqualToString:@"AXBoundsForRange"]) {
        NSRange range;
        if (![parameter isKindOfClass:[NSValue class]]) {
            return nil;
        }
        range = a11y_nsax_clamp_range([(NSValue *)parameter rangeValue], length);
        if ([attribute isEqualToString:@"AXStringForRange"]) {
            return [text substringWithRange:range];
        } else if ([attribute isEqualToString:@"AXAttributedStringForRange"]) {
            return [[[NSAttributedString alloc] initWithString:[text substringWithRange:range]] autorelease];
        } else {
            NSRect screen;
            if (![self a11yScreenFrame:&screen]) {
                return nil;
            }
            return [NSValue valueWithRect:screen];
        }
    }
    if ([attribute isEqualToString:@"AXLineForIndex"] && [parameter isKindOfClass:[NSNumber class]]) {
        return [NSNumber numberWithUnsignedInteger:
            a11y_nsax_line_of(text, [(NSNumber *)parameter unsignedIntegerValue])];
    }
    if ([attribute isEqualToString:@"AXRangeForLine"] && [parameter isKindOfClass:[NSNumber class]]) {
        NSUInteger wanted = [(NSNumber *)parameter unsignedIntegerValue];
        NSUInteger start = 0;
        NSUInteger line = 0;
        while (start < length) {
            NSRange run = [text lineRangeForRange:NSMakeRange(start, 0)];
            if (line == wanted) {
                return [NSValue valueWithRange:run];
            }
            start = run.location + run.length;
            ++line;
        }
        return [NSValue valueWithRange:NSMakeRange(length, 0)];
    }
    if (([attribute isEqualToString:@"AXRangeForIndex"]
         || [attribute isEqualToString:@"AXStyleRangeForIndex"])
        && [parameter isKindOfClass:[NSNumber class]]) {
        NSUInteger index = [(NSNumber *)parameter unsignedIntegerValue];
        if ([attribute isEqualToString:@"AXStyleRangeForIndex"]) {
            return [NSValue valueWithRange:NSMakeRange(0, length)];
        }
        if (index >= length) {
            return [NSValue valueWithRange:NSMakeRange(length, 0)];
        }
        return [NSValue valueWithRange:[text rangeOfComposedCharacterSequenceAtIndex:index]];
    }
    if ([attribute isEqualToString:@"AXRangeForPosition"]) {
        return [NSValue valueWithRange:NSMakeRange(0, 0)];
    }
    return nil;
}

- (NSArray *)accessibilityActionNames {
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_ACTION_NAMES];
    id value = [self a11yCopyValueForSelector:A11Y_NSAX_SELECTOR_ACTION_NAMES
                                      operand:0u];
    return [value isKindOfClass:[NSArray class]] ? value : [NSArray array];
}

- (void)accessibilityPerformAction:(NSString *)action {
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_PERFORM_ACTION
                       operand:a11y_nsax_action_operand(action)];
}

- (id)accessibilityParent {
    if (a11y_attached_parent != nil) {
        return a11y_attached_parent;
    }
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_PARENT];
    NSArray *items = [self a11yCopyObjectsForSelector:A11Y_NSAX_SELECTOR_PARENT
                                              operand:0u];
    return [items count] > 0 ? [items objectAtIndex:0] : nil;
}

- (NSArray *)accessibilityChildren {
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_CHILDREN];
    NSArray *items =
        [self a11yCopyObjectsForSelector:A11Y_NSAX_SELECTOR_CHILDREN
                                 operand:0u];
    return items != nil ? items : [NSArray array];
}

- (id)accessibilityChildAtIndex:(NSInteger)index {
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_CHILD_AT_INDEX
                       operand:a11y_nsax_positive_index_operand(index)];
    NSArray *items =
        [self a11yCopyObjectsForSelector:A11Y_NSAX_SELECTOR_CHILD_AT_INDEX
                                 operand:a11y_nsax_positive_index_operand(index)];
    return [items count] > 0 ? [items objectAtIndex:0] : nil;
}

- (id)accessibilityHitTest:(NSPoint)point {
    long long point_x = 0;
    long long point_y = 0;
    if (point.x < (CGFloat)LLONG_MIN || point.x > (CGFloat)LLONG_MAX ||
        point.y < (CGFloat)LLONG_MIN || point.y > (CGFloat)LLONG_MAX) {
        return nil;
    }
    point_x = (long long)point.x;
    point_y = (long long)point.y;
    /* The point is on the screen, in points from the bottom left; the tree is
       in the window's pixels from the top left of its client area. */
    if (a11y_attached_window != nil
        && [a11y_attached_window isKindOfClass:[NSWindow class]]) {
        NSWindow *window = (NSWindow *)a11y_attached_window;
        NSRect content = [window contentRectForFrameRect:[window frame]];
        CGFloat scale = [window backingScaleFactor];
        if (scale <= 0.0) {
            scale = 1.0;
        }
        point_x = (long long)((point.x - content.origin.x) * scale);
        point_y = (long long)((content.origin.y + content.size.height - point.y) * scale);
    }
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_HIT_TEST];
    NSArray *items =
        [self a11yCopyObjectsForSelector:A11Y_NSAX_SELECTOR_HIT_TEST
                                 operand:0u
                                   pointX:point_x
                                   pointY:point_y];
    return [items count] > 0 ? [items objectAtIndex:0] : nil;
}

- (id)accessibilityFocusedUIElement {
    [self a11yDispatchSelector:A11Y_NSAX_SELECTOR_FOCUSED_UI_ELEMENT];
    NSArray *items =
        [self a11yCopyObjectsForSelector:A11Y_NSAX_SELECTOR_FOCUSED_UI_ELEMENT
                                 operand:0u];
    return [items count] > 0 ? [items objectAtIndex:0] : nil;
}

- (void)accessibilityPostNotification:(NSString *)notification {
    unsigned int operand = a11y_nsax_notification_operand(notification);
    if ([self a11yDispatchSelector:A11Y_NSAX_SELECTOR_POST_NOTIFICATION
                           operand:operand] != 0
        && notification != nil) {
        NSAccessibilityPostNotification(self, notification);
    }
}
@end

@implementation A11yNSAXHostView
- (id)initWithFrame:(NSRect)frame root:(A11yNSAXElement *)root {
    self = [super initWithFrame:frame];
    if (self != nil) {
        a11y_root = [root retain];
        [self setAccessibilityElement:NO];
    }
    return self;
}

- (void)dealloc {
    [a11y_root release];
    [super dealloc];
}

- (NSArray *)accessibilityChildren {
    return a11y_root != nil ? [NSArray arrayWithObject:a11y_root] : [NSArray array];
}

- (id)accessibilityHitTest:(NSPoint)point {
    (void)point;
    return a11y_root;
}

- (id)accessibilityFocusedUIElement {
    return a11y_root;
}
@end

@implementation A11yNSAXProcessRootHost
- (id)initWithRoot:(A11yNSAXElement *)root {
    self = [super init];
    if (self != nil) {
        NSRect frame = NSMakeRect(32.0, 32.0, 96.0, 64.0);
        a11y_root = [root retain];
        a11y_view = [[A11yNSAXHostView alloc] initWithFrame:frame root:a11y_root];
        a11y_window = [[NSWindow alloc] initWithContentRect:frame
                                                  styleMask:NSWindowStyleMaskBorderless
                                                    backing:NSBackingStoreBuffered
                                                      defer:NO];
        if (a11y_window == nil || a11y_view == nil) {
            [self release];
            return nil;
        }
        [a11y_window setReleasedWhenClosed:NO];
        [a11y_window setContentView:a11y_view];
        [a11y_window setAccessibilityElement:YES];
        [a11y_window setAccessibilityChildren:[NSArray arrayWithObject:a11y_view]];
        [a11y_window orderFrontRegardless];
    }
    return self;
}

- (void)dealloc {
    [a11y_window orderOut:nil];
    [a11y_window close];
    [a11y_window release];
    [a11y_view release];
    [a11y_root release];
    [super dealloc];
}

/* A window's content view is the toolkit's own and answers a hit test with
   itself, so the screen reader never reaches the tree shown in it. Give
   that one view a subclass of its class -- made once per class at run time,
   as key-value observing does -- whose hit test asks the tree first. */
static char a11y_nsax_hosted_root_key;

static id a11y_nsax_hosted_hit_test(id self, SEL command, NSPoint point) {
    id root = objc_getAssociatedObject(self, &a11y_nsax_hosted_root_key);
    struct objc_super parent;
    if (root != nil) {
        id hit = [root accessibilityHitTest:point];
        if (hit != nil) {
            return hit;
        }
    }
    parent.receiver = self;
    parent.super_class = class_getSuperclass(object_getClass(self));
    return ((id (*)(struct objc_super *, SEL, NSPoint))objc_msgSendSuper)(&parent, command, point);
}

static void a11y_nsax_host_hit_tests(NSView *view, id root) {
    Class current = object_getClass(view);
    NSString *name;
    Class hosted;

    objc_setAssociatedObject(view, &a11y_nsax_hosted_root_key, root, OBJC_ASSOCIATION_ASSIGN);
    if ([NSStringFromClass(current) hasPrefix:@"A11yKitHosted_"]) {
        return;
    }
    name = [@"A11yKitHosted_" stringByAppendingString:NSStringFromClass(current)];
    hosted = NSClassFromString(name);
    if (hosted == Nil) {
        hosted = objc_allocateClassPair(current, [name UTF8String], 0);
        if (hosted == Nil) {
            return;
        }
        class_addMethod(hosted, @selector(accessibilityHitTest:),
                        (IMP)a11y_nsax_hosted_hit_test, "@@:{CGPoint=dd}");
        objc_registerClassPair(hosted);
    }
    object_setClass(view, hosted);
}

/* Show the root in Window, the application's own, in place of the bridge's
   window: as a child of its content view, which is where a screen reader
   looks. */
- (int)a11yAttachToWindow:(NSWindow *)window {
    NSView *content = [window contentView];
    if (content == nil || a11y_root == nil) {
        return 0;
    }
    [a11y_root a11yAttachToParent:content window:window];
    [content setAccessibilityChildren:[NSArray arrayWithObject:a11y_root]];
    a11y_nsax_host_hit_tests(content, a11y_root);
    [a11y_window orderOut:nil];
    return 1;
}

/* Show the element of Node in Window, a further window of the application,
   as its content view's child. */
- (int)a11yAttachNode:(unsigned long long)node toWindow:(NSWindow *)window {
    NSView *content = [window contentView];
    A11yNSAXElement *element;
    if (content == nil || a11y_root == nil) {
        return 0;
    }
    element = [a11y_root a11yCreateElementForNode:node];
    if (element == nil) {
        return 0;
    }
    [element a11yAttachToParent:content window:window];
    [content setAccessibilityChildren:[NSArray arrayWithObject:element]];
    a11y_nsax_host_hit_tests(content, element);
    return 1;
}

/* Post Notification on the element of Node rather than the root: a focus
   moved there, or that window's children changed. */
- (int)a11yPostNotificationCode:(unsigned int)notification forNode:(unsigned long long)node {
    NSString *name = a11y_nsax_notification_name(notification);
    A11yNSAXElement *element;
    if (name == nil || a11y_root == nil) {
        return 0;
    }
    element = [a11y_root a11yCreateElementForNode:node];
    if (element == nil) {
        return 0;
    }
    NSAccessibilityPostNotification(element, name);
    return 1;
}

- (int)a11yPostNotificationCode:(unsigned int)notification {
    NSString *name = a11y_nsax_notification_name(notification);
    if (name == nil || a11y_root == nil) {
        return 0;
    }
    [a11y_root accessibilityPostNotification:name];
    return 1;
}
@end
#endif

static int a11y_nsax_bounded_utf8_length(const char *text,
                                         unsigned long long *length) {
    unsigned long long index;

    if (text == 0 || length == 0) {
        return 0;
    }

    for (index = 0; index <= A11Y_NSAX_MAX_UTF8_BYTES; ++index) {
        if (text[index] == '\0') {
            *length = index;
            return 1;
        }
    }

    return 0;
}

unsigned int a11y_nsax_bridge_is_macos(void) {
#if defined(__APPLE__) && defined(__MACH__)
    return 1;
#else
    return 0;
#endif
}

void *a11y_nsax_create_autorelease_pool(void) {
    @try {
        return [[NSAutoreleasePool alloc] init];
    } @catch (...) {
        return 0;
    }
}

void a11y_nsax_drain_autorelease_pool(void *pool) {
    @try {
        [(id)pool drain];
    } @catch (...) {
    }
}

void *a11y_nsax_retain_object(void *object) {
    @try {
        return [(id)object retain];
    } @catch (...) {
        return 0;
    }
}

void a11y_nsax_release_object(void *object) {
    @try {
        [(id)object release];
    } @catch (...) {
    }
}

void *a11y_nsax_copy_utf8_string(const char *text) {
    @try {
        unsigned long long length = 0;

        if (text == 0) {
            return 0;
        }
        if (!a11y_nsax_bounded_utf8_length(text, &length)) {
            return 0;
        }
        if (length > (unsigned long long)NSUIntegerMax) {
            return 0;
        }
        return [[NSString alloc] initWithBytes:text
                                        length:(NSUInteger)length
                                      encoding:NSUTF8StringEncoding];
    } @catch (...) {
        return 0;
    }
}

void *a11y_nsax_copy_uint32_array(const unsigned int *items,
                                  unsigned long long count) {
    @try {
        if (items == 0 && count != 0) {
            return 0;
        }
        if (count > A11Y_NSAX_MAX_ARRAY_COUNT ||
            count > (unsigned long long)NSUIntegerMax) {
            return 0;
        }

        NSMutableArray *array =
            [[NSMutableArray alloc] initWithCapacity:(NSUInteger)count];
        for (unsigned long long index = 0; index < count; ++index) {
            [array addObject:[NSNumber numberWithUnsignedInt:items[index]]];
        }
        return array;
    } @catch (...) {
        return 0;
    }
}

void *a11y_nsax_create_virtual_element(a11y_nsax_callback callback,
                                       unsigned long long session,
                                       unsigned long long node,
                                       void *context) {
#if defined(__APPLE__) && defined(__MACH__)
    @try {
        if (callback == 0 || session == 0 || node == 0) {
            return 0;
        }
        return [[A11yNSAXElement alloc] initWithSession:session
                                                   node:node
                                               callback:callback
                                          valueCallback:0
                                         objectCallback:0
                                                context:context];
    } @catch (...) {
        return 0;
    }
#else
    (void)callback;
    (void)session;
    (void)node;
    (void)context;
    return 0;
#endif
}

void *a11y_nsax_create_virtual_element_with_value_callback(
    a11y_nsax_callback callback,
    a11y_nsax_value_callback value_callback,
    unsigned long long session,
    unsigned long long node,
    void *context) {
#if defined(__APPLE__) && defined(__MACH__)
    @try {
        if (callback == 0 || value_callback == 0 || session == 0 ||
            node == 0) {
            return 0;
        }
        return [[A11yNSAXElement alloc] initWithSession:session
                                                   node:node
                                               callback:callback
                                          valueCallback:value_callback
                                         objectCallback:0
                                                context:context];
    } @catch (...) {
        return 0;
    }
#else
    (void)callback;
    (void)value_callback;
    (void)session;
    (void)node;
    (void)context;
    return 0;
#endif
}

void *a11y_nsax_create_virtual_element_with_callbacks(
    a11y_nsax_callback callback,
    a11y_nsax_value_callback value_callback,
    a11y_nsax_object_callback object_callback,
    unsigned long long session,
    unsigned long long node,
    void *context) {
#if defined(__APPLE__) && defined(__MACH__)
    @try {
        if (callback == 0 || value_callback == 0 || object_callback == 0 ||
            session == 0 || node == 0) {
            return 0;
        }
        return [[A11yNSAXElement alloc] initWithSession:session
                                                   node:node
                                               callback:callback
                                          valueCallback:value_callback
                                         objectCallback:object_callback
                                                context:context];
    } @catch (...) {
        return 0;
    }
#else
    (void)callback;
    (void)value_callback;
    (void)object_callback;
    (void)session;
    (void)node;
    (void)context;
    return 0;
#endif
}

void *a11y_nsax_install_process_root(
    a11y_nsax_callback callback,
    a11y_nsax_value_callback value_callback,
    a11y_nsax_object_callback object_callback,
    unsigned long long session,
    unsigned long long node,
    void *context) {
#if defined(__APPLE__) && defined(__MACH__)
    A11yNSAXElement *root = nil;

    @try {
        if (callback == 0 || value_callback == 0 || object_callback == 0 ||
            session == 0 || node == 0) {
            return 0;
        }

        [NSApplication sharedApplication];
        /* An accessibility client can talk only to a process that has
           finished launching as an application. A windowing toolkit does
           that itself; a program without one has not, so do it here. */
        if (![[NSRunningApplication currentApplication] isFinishedLaunching]) {
            if ([NSApp activationPolicy] == NSApplicationActivationPolicyProhibited) {
                [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
            }
            [NSApp finishLaunching];
        }
        root = [[A11yNSAXElement alloc] initWithSession:session
                                                   node:node
                                               callback:callback
                                          valueCallback:value_callback
                                         objectCallback:object_callback
                                                context:context];
        if (root == nil) {
            return 0;
        }
        /* A new process root starts a new session: drop the old one's
           elements, and let the root be the one its children name. */
        if (a11y_nsax_elements == nil) {
            a11y_nsax_elements = [[NSMutableDictionary alloc] init];
        }
        [a11y_nsax_elements removeAllObjects];
        [a11y_nsax_elements setObject:root forKey:a11y_nsax_element_key(session, node)];

        A11yNSAXProcessRootHost *host =
            [[A11yNSAXProcessRootHost alloc] initWithRoot:root];
        [root release];
        return host;
    } @catch (...) {
        if (root != nil) {
            [root release];
        }
        return 0;
    }
#else
    (void)callback;
    (void)value_callback;
    (void)object_callback;
    (void)session;
    (void)node;
    (void)context;
    return 0;
#endif
}

unsigned int a11y_nsax_virtual_element_matches(void *object,
                                              unsigned long long session,
                                              unsigned long long node) {
#if defined(__APPLE__) && defined(__MACH__)
    @try {
        if (object == 0 || session == 0 || node == 0) {
            return 0;
        }
        if (![(id)object isKindOfClass:[A11yNSAXElement class]]) {
            return 0;
        }
        A11yNSAXElement *element = (A11yNSAXElement *)object;
        return ([element a11ySession] == session && [element a11yNode] == node)
            ? 1u
            : 0u;
    } @catch (...) {
        return 0;
    }
#else
    (void)object;
    (void)session;
    (void)node;
    return 0;
#endif
}

unsigned int a11y_nsax_probe_virtual_element_bridge(
    a11y_nsax_callback callback,
    unsigned long long session,
    unsigned long long node,
    void *context) {
#if defined(__APPLE__) && defined(__MACH__)
    A11yNSAXElement *element = nil;
    unsigned int mask = 0;

    @try {
        if (callback == 0 || session == 0 || node == 0) {
            return 0;
        }

        @autoreleasepool {
            element = [[A11yNSAXElement alloc] initWithSession:session
                                                          node:node
                                                      callback:callback
                                                valueCallback:0
                                               objectCallback:0
                                                       context:context];
            if (element == nil) {
                return 0;
            }
            mask |= A11Y_NSAX_PROBE_ELEMENT_CREATED;

            if (a11y_nsax_virtual_element_matches(element, session, node) != 0) {
                mask |= A11Y_NSAX_PROBE_IDENTITY_MATCHED;
            }

            [element accessibilityAttributeNames];
            mask |= A11Y_NSAX_PROBE_ATTRIBUTE_NAMES_DISPATCHED;
            [element accessibilityAttributeValue:@"AXRole"];
            mask |= A11Y_NSAX_PROBE_ATTRIBUTE_VALUE_DISPATCHED;
            [element accessibilityIsAttributeSettable:@"AXValue"];
            mask |= A11Y_NSAX_PROBE_SETTABLE_DISPATCHED;
            [element accessibilityActionNames];
            mask |= A11Y_NSAX_PROBE_ACTION_NAMES_DISPATCHED;
            [element accessibilityParent];
            mask |= A11Y_NSAX_PROBE_PARENT_DISPATCHED;
            [element accessibilityChildren];
            mask |= A11Y_NSAX_PROBE_CHILDREN_DISPATCHED;
            [element accessibilityChildAtIndex:0];
            mask |= A11Y_NSAX_PROBE_CHILD_AT_INDEX_DISPATCHED;
            [element accessibilityHitTest:NSMakePoint(0.0, 0.0)];
            mask |= A11Y_NSAX_PROBE_HIT_TEST_DISPATCHED;
            [element accessibilityFocusedUIElement];
            mask |= A11Y_NSAX_PROBE_FOCUSED_DISPATCHED;
            [element accessibilityPostNotification:NSAccessibilityCreatedNotification];
            mask |= A11Y_NSAX_PROBE_NOTIFICATION_DISPATCHED;

            [element release];
            element = nil;
            mask |= A11Y_NSAX_PROBE_RELEASED;
        }

        return mask;
    } @catch (...) {
        if (element != nil) {
            [element release];
        }
        return 0;
    }
#else
    (void)callback;
    (void)session;
    (void)node;
    (void)context;
    return 0;
#endif
}

unsigned int a11y_nsax_probe_value_returning_virtual_element_bridge(
    a11y_nsax_callback callback,
    a11y_nsax_value_callback value_callback,
    unsigned long long session,
    unsigned long long node,
    void *context) {
#if defined(__APPLE__) && defined(__MACH__)
    A11yNSAXElement *element = nil;
    unsigned int mask = 0;

    @try {
        if (callback == 0 || value_callback == 0 || session == 0 ||
            node == 0) {
            return 0;
        }

        @autoreleasepool {
            element = [[A11yNSAXElement alloc] initWithSession:session
                                                          node:node
                                                      callback:callback
                                                 valueCallback:value_callback
                                                objectCallback:0
                                                       context:context];
            if (element == nil) {
                return 0;
            }
            mask |= A11Y_NSAX_PROBE_ELEMENT_CREATED;

            if (a11y_nsax_virtual_element_matches(element, session, node) != 0) {
                mask |= A11Y_NSAX_PROBE_IDENTITY_MATCHED;
            }
            if ([[element accessibilityAttributeNames] count] > 0) {
                mask |= A11Y_NSAX_PROBE_ATTRIBUTE_NAMES_DISPATCHED;
            }
            if ([element accessibilityAttributeValue:@"AXRole"] != nil &&
                [element accessibilityAttributeValue:@"AXFrame"] != nil) {
                mask |= A11Y_NSAX_PROBE_ATTRIBUTE_VALUE_DISPATCHED;
            }
            if ([[element accessibilityActionNames] count] > 0) {
                mask |= A11Y_NSAX_PROBE_ACTION_NAMES_DISPATCHED;
            }

            [element release];
            element = nil;
            mask |= A11Y_NSAX_PROBE_RELEASED;
        }

        return mask;
    } @catch (...) {
        if (element != nil) {
            [element release];
        }
        return 0;
    }
#else
    (void)callback;
    (void)value_callback;
    (void)session;
    (void)node;
    (void)context;
    return 0;
#endif
}

unsigned int a11y_nsax_probe_object_returning_virtual_element_bridge(
    a11y_nsax_callback callback,
    a11y_nsax_value_callback value_callback,
    a11y_nsax_object_callback object_callback,
    unsigned long long session,
    unsigned long long node,
    void *context) {
#if defined(__APPLE__) && defined(__MACH__)
    A11yNSAXElement *element = nil;
    unsigned int mask = 0;

    @try {
        if (callback == 0 || value_callback == 0 || object_callback == 0 ||
            session == 0 || node == 0) {
            return 0;
        }

        @autoreleasepool {
            element = [[A11yNSAXElement alloc] initWithSession:session
                                                          node:node
                                                      callback:callback
                                                 valueCallback:value_callback
                                                objectCallback:object_callback
                                                       context:context];
            if (element == nil) {
                return 0;
            }
            mask |= A11Y_NSAX_PROBE_ELEMENT_CREATED;

            NSArray *children = [element accessibilityChildren];
            if ([children count] > 0) {
                mask |= A11Y_NSAX_PROBE_CHILDREN_DISPATCHED;
                id child = [children objectAtIndex:0];
                if (a11y_nsax_virtual_element_matches(child, session, 3u) != 0) {
                    mask |= A11Y_NSAX_PROBE_IDENTITY_MATCHED;
                }
            }

            if ([element accessibilityChildAtIndex:0] != nil) {
                mask |= A11Y_NSAX_PROBE_CHILD_AT_INDEX_DISPATCHED;
            }
            id title_element = [element accessibilityAttributeValue:@"AXTitleUIElement"];
            if ([title_element isKindOfClass:[NSArray class]] &&
                [(NSArray *)title_element count] > 0) {
                mask |= A11Y_NSAX_PROBE_ATTRIBUTE_VALUE_DISPATCHED;
            }
            if ([element accessibilityHitTest:NSMakePoint(0.0, 0.0)] != nil) {
                mask |= A11Y_NSAX_PROBE_HIT_TEST_DISPATCHED;
            }
            if ([element accessibilityFocusedUIElement] != nil) {
                mask |= A11Y_NSAX_PROBE_FOCUSED_DISPATCHED;
            }

            [element release];
            element = nil;
            mask |= A11Y_NSAX_PROBE_RELEASED;
        }

        return mask;
    } @catch (...) {
        if (element != nil) {
            [element release];
        }
        return 0;
    }
#else
    (void)callback;
    (void)value_callback;
    (void)object_callback;
    (void)session;
    (void)node;
    (void)context;
    return 0;
#endif
}

unsigned int a11y_nsax_probe_public_ax_client_for_pid(int process_id) {
#if defined(__APPLE__) && defined(__MACH__)
    AXUIElementRef application = 0;
    CFArrayRef attribute_names = 0;
    CFTypeRef role_value = 0;
    CFTypeRef windows_value = 0;
    CFTypeRef children_value = 0;
    CFTypeRef root_role_value = 0;
    unsigned int mask = 0;

    @try {
        if (process_id <= 0) {
            return 0;
        }

        (void)AXIsProcessTrusted();
        mask |= A11Y_NSAX_PUBLIC_AX_PROBE_TRUST_CHECKED;

        application = AXUIElementCreateApplication((pid_t)process_id);
        if (application == 0) {
            return mask;
        }
        mask |= A11Y_NSAX_PUBLIC_AX_PROBE_APPLICATION_CREATED;

        (void)AXUIElementCopyAttributeNames(application, &attribute_names);
        mask |= A11Y_NSAX_PUBLIC_AX_PROBE_ATTRIBUTE_NAMES_ATTEMPTED;
        if (attribute_names != 0) {
            CFRelease(attribute_names);
            attribute_names = 0;
        }

        (void)AXUIElementCopyAttributeValue(application,
                                           kAXRoleAttribute,
                                           &role_value);
        mask |= A11Y_NSAX_PUBLIC_AX_PROBE_ROLE_ATTEMPTED;
        if (role_value != 0) {
            CFRelease(role_value);
            role_value = 0;
        }

        (void)AXUIElementCopyAttributeValue(application,
                                           kAXWindowsAttribute,
                                           &windows_value);
        mask |= A11Y_NSAX_PUBLIC_AX_PROBE_WINDOWS_ATTEMPTED;
        if (windows_value != 0 && CFGetTypeID(windows_value) == CFArrayGetTypeID() &&
            CFArrayGetCount((CFArrayRef)windows_value) > 0) {
            AXUIElementRef window =
                (AXUIElementRef)CFArrayGetValueAtIndex((CFArrayRef)windows_value, 0);
            (void)AXUIElementCopyAttributeValue(window,
                                               kAXChildrenAttribute,
                                               &children_value);
            mask |= A11Y_NSAX_PUBLIC_AX_PROBE_WINDOW_CHILDREN_ATTEMPTED;
            if (children_value != 0 &&
                CFGetTypeID(children_value) == CFArrayGetTypeID() &&
                CFArrayGetCount((CFArrayRef)children_value) > 0) {
                AXUIElementRef child =
                    (AXUIElementRef)CFArrayGetValueAtIndex((CFArrayRef)children_value, 0);
                (void)AXUIElementCopyAttributeValue(child,
                                                   kAXRoleAttribute,
                                                   &root_role_value);
                mask |= A11Y_NSAX_PUBLIC_AX_PROBE_ROOT_ROLE_ATTEMPTED;
            }
        }
        if (root_role_value != 0) {
            CFRelease(root_role_value);
            root_role_value = 0;
        }
        if (children_value != 0) {
            CFRelease(children_value);
            children_value = 0;
        }
        if (windows_value != 0) {
            CFRelease(windows_value);
            windows_value = 0;
        }

        CFRelease(application);
        application = 0;
        mask |= A11Y_NSAX_PUBLIC_AX_PROBE_RELEASED;

        return mask;
    } @catch (...) {
        if (root_role_value != 0) {
            CFRelease(root_role_value);
        }
        if (children_value != 0) {
            CFRelease(children_value);
        }
        if (windows_value != 0) {
            CFRelease(windows_value);
        }
        if (role_value != 0) {
            CFRelease(role_value);
        }
        if (attribute_names != 0) {
            CFRelease(attribute_names);
        }
        if (application != 0) {
            CFRelease(application);
        }
        return 0;
    }
#else
    (void)process_id;
    return 0;
#endif
}

int a11y_nsax_dispatch_selector(a11y_nsax_callback callback,
                                unsigned long long session,
                                unsigned long long node,
                                unsigned int selector,
                                void *context) {
    if (callback == 0) {
        return 0;
    }
    return callback(session, node, selector, 0u, context);
}

int a11y_nsax_dispatch_selector_frame(a11y_nsax_callback callback,
                                      const unsigned long long *frame,
                                      void *context) {
    if (callback == 0 || frame == 0) {
        return 0;
    }
    return callback(frame[0],
                    frame[1],
                    (unsigned int)frame[2],
                    (unsigned int)frame[3],
                    context);
}

int a11y_nsax_post_notification(a11y_nsax_callback callback,
                                unsigned long long session,
                                unsigned long long node,
                                unsigned int notification,
                                void *context) {
    if (callback == 0) {
        return 0;
    }
    return callback(session,
                    node,
                    A11Y_NSAX_SELECTOR_POST_NOTIFICATION,
                    notification,
                    context);
}

/* Show the process root's tree in the application's window Window (an
   NSWindow). Returns 1 when it is shown there. */
int a11y_nsax_attach_process_root_to_window(void *host, void *window) {
#if defined(__APPLE__) && defined(__MACH__)
    @try {
        if (host == 0 || window == 0
            || ![(id)host isKindOfClass:[A11yNSAXProcessRootHost class]]
            || ![(id)window isKindOfClass:[NSWindow class]]) {
            return 0;
        }
        return [(A11yNSAXProcessRootHost *)host a11yAttachToWindow:(NSWindow *)window];
    } @catch (...) {
        return 0;
    }
#else
    (void)host;
    (void)window;
    return 0;
#endif
}

/* Show the element of Node, a top-level node of the published tree, in the
   application's further window Window (an NSWindow). Returns 1 when shown. */
int a11y_nsax_attach_node_to_window(void *host, void *window, unsigned long long node) {
#if defined(__APPLE__) && defined(__MACH__)
    @try {
        if (host == 0 || window == 0 || node == 0
            || ![(id)host isKindOfClass:[A11yNSAXProcessRootHost class]]
            || ![(id)window isKindOfClass:[NSWindow class]]) {
            return 0;
        }
        return [(A11yNSAXProcessRootHost *)host a11yAttachNode:node toWindow:(NSWindow *)window];
    } @catch (...) {
        return 0;
    }
#else
    (void)host;
    (void)window;
    (void)node;
    return 0;
#endif
}

/* Post Notification on the element of Node. Returns 1 when posted. */
int a11y_nsax_post_notification_for_node(void *host, unsigned long long node,
                                         unsigned int notification) {
#if defined(__APPLE__) && defined(__MACH__)
    @try {
        if (host == 0 || node == 0
            || ![(id)host isKindOfClass:[A11yNSAXProcessRootHost class]]) {
            return 0;
        }
        return [(A11yNSAXProcessRootHost *)host a11yPostNotificationCode:notification forNode:node];
    } @catch (...) {
        return 0;
    }
#else
    (void)host;
    (void)node;
    (void)notification;
    return 0;
#endif
}

/* A message for VoiceOver to speak: an announcement request, posted on
   the application (none yet: dropped), high priority when assertive.
   Text is UTF-8. */
int a11y_nsax_announce(const char *text, unsigned int assertive) {
#if defined(__APPLE__) && defined(__MACH__)
    @try {
        NSString *message;
        if (text == 0 || text[0] == 0) {
            return 0;
        }
        message = [NSString stringWithUTF8String:text];
        if (message == nil || NSApp == nil) {
            return 0;
        }
        NSAccessibilityPostNotificationWithUserInfo(
            NSApp,
            NSAccessibilityAnnouncementRequestedNotification,
            @{ NSAccessibilityAnnouncementKey : message,
               NSAccessibilityPriorityKey :
                   @(assertive ? NSAccessibilityPriorityHigh : NSAccessibilityPriorityMedium) });
        return 1;
    } @catch (...) {
        return 0;
    }
#else
    (void)text;
    (void)assertive;
    return 0;
#endif
}

int a11y_nsax_post_notification_for_object(void *object,
                                           unsigned int notification) {
#if defined(__APPLE__) && defined(__MACH__)
    @try {
        if (object == 0 || notification == 0u) {
            return 0;
        }
        id target = (id)object;
        if ([target isKindOfClass:[A11yNSAXProcessRootHost class]]) {
            return [(A11yNSAXProcessRootHost *)target
                a11yPostNotificationCode:notification];
        }
        if ([target isKindOfClass:[A11yNSAXElement class]]) {
            NSString *name = a11y_nsax_notification_name(notification);
            if (name == nil) {
                return 0;
            }
            [(A11yNSAXElement *)target accessibilityPostNotification:name];
            return 1;
        }
        return 0;
    } @catch (...) {
        return 0;
    }
#else
    (void)object;
    (void)notification;
    return 0;
#endif
}
