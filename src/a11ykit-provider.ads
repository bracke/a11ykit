with System;

with A11ykit.Tree;
with A11y.Results;

--  Legacy compatibility seam that publishes an A11ykit.Tree accessibility
--  tree through the new A11y session/backend model. Each host has its own body
--  (AT-SPI over D-Bus on Linux, UI Automation on Windows, NSAccessibility on
--  macOS); the spec is shared so a consumer talks to one API regardless of
--  host.
--
--  IMPLEMENTATION STATUS: Publish now validates a legacy A11ykit.Tree through
--  the new A11y session model and pumps its semantic events through the
--  target-aware default backend selector. On Linux, Publish first attempts
--  hostkit-backed AT-SPI startup, application-root registration, semantic
--  signal queueing, and a bounded serve cycle. If a native transport is
--  unavailable or incomplete, the default selector falls back to the validating
--  Null backend and records that fallback. A consumer must treat Available
--  False as "not registered with a native host service", never as proof that
--  semantic validation is disabled.
package A11ykit.Provider is

   --  Is a host screen-reader service reachable and has a provider registered
   --  with it? False when no accessibility service is running or native
   --  registration has not completed.
   function Available return Boolean;

   --  Is an assistive technology (a screen reader, a magnifier, a UI
   --  Automation client) listening to this application? Cheap enough to ask
   --  on every frame. It lets an application publish less often while
   --  nobody is listening, never not at all: an assistive technology finds
   --  the application through a published tree, and is answered from the
   --  last one until the application publishes again.
   --
   --  Windows answers with UI Automation's own UiaClientsAreListening; on
   --  Linux and macOS it is True once an assistive technology has called
   --  into the published tree, and stays True. Where the host has no
   --  provider it is False.
   --
   --  @return True when an assistive technology is listening.
   function Listening return Boolean;

   --  Register the application with the host accessibility service so a screen
   --  reader can discover it. Idempotent. Platform bodies may defer actual
   --  registration until Publish has a root node to expose.
   procedure Start;

   --  Unregister and release the host connection. Idempotent.
   procedure Stop;

   --  Make Tree the application's current published accessibility tree. The
   --  compatibility facade validates and pumps the semantic session events
   --  through the target-aware default backend selector. Linux attempts native
   --  AT-SPI registration before recording a structured fallback to the
   --  validating Null backend when the transport is unavailable.
   --
   --  @param Tree The accessibility tree to publish.
   procedure Publish (Tree : A11ykit.Tree.Accessibility_Tree);

   --  Expose the published tree through the application's own windows, the
   --  ones a screen reader looks at: Window is the native handle (an HWND on
   --  Windows, an NSWindow on macOS) of the window showing the tree's
   --  Top_Level-th node without a parent, counted in tree order. Call it once
   --  the window exists, and again when the windows change; it holds for
   --  later publishes. Linux reaches the tree through the accessibility bus
   --  and needs no window, so there it does nothing.
   procedure Attach_Window (Window : System.Address; Top_Level : Positive := 1);

   --  Answer whatever the host's screen reader has asked since the last call,
   --  from the most recently published tree, without waiting. A screen reader
   --  queries an application at any time, not only when its tree changes, so
   --  an application calls this from its event loop on every iteration. A
   --  no-op where the host delivers queries some other way.
   procedure Service;

   --  Tell the screen reader the application's window gained (True) or lost
   --  (False) the keyboard focus. A screen reader announces a window and
   --  starts following its focus when it hears the window activate; an
   --  application calls this when its window's focus changes.
   procedure Set_Active (Active : Boolean);

   --  Something the screen reader asked the application to do to a node of
   --  the last published tree: activate it (as a double-click or Enter
   --  would -- open it), move the keyboard focus to it, or select it (as a
   --  single click would, without opening it). Node is the node's index in
   --  that tree and Bounds its rectangle, so the application can act on it as
   --  on a click there.
   --  A screen reader may also move a text node's caret to First, or select
   --  the run [First, Last) of its text (an empty run clears the selection),
   --  in characters of the node's Content.
   type Request_Kind is
     (Activate_Request, Focus_Request, Select_Request, Set_Caret_Request, Select_Text_Request);

   type Request is record
      Kind   : Request_Kind := Activate_Request;
      Node   : Natural := 0;
      Bounds : A11ykit.Rectangle;
      First  : Natural := 0;
      Last   : Natural := 0;
   end record;

   --  The oldest request not yet taken; an application calls this from its
   --  event loop until it answers False.
   function Next_Request (Item : out Request) return Boolean;

   --  How urgently an announcement is spoken: after what the screen reader
   --  is saying (Polite), or interrupting it (Assertive).
   type Urgency is (Polite, Assertive);

   --  Have the screen reader speak Message (UTF-8), as for something that
   --  changed without moving the focus: a page turned, a search finished.
   --  A no-op where no screen reader listens.
   procedure Announce (Message : String; Level : Urgency := Polite);

   --  Result of the most recent compatibility publication attempt. This is
   --  semantic/backend validation state, not proof that a native host provider
   --  is registered; Available remains the native-registration truth.
   function Last_Publish_Status return A11y.Results.Status_Code;

   --  Number of semantic events delivered to the validating backend by the most
   --  recent Publish call.
   function Last_Published_Event_Count return Natural;

   --  Backend that consumed events during the most recent Publish call.
   function Last_Publish_Backend_Name return String;

   --  True when the target-aware default selection used a fallback backend.
   function Last_Publish_Used_Fallback return Boolean;

   --  Status reported by backend selection before the most recent Publish call.
   function Last_Publish_Selection_Status return A11y.Results.Status_Code;

   --  The host accessibility technology this platform's provider targets,
   --  using the same hostkit-backed naming as A11y.Platforms.Native_Backend_Name.
   --  Diagnostics only; Available is the truth about whether it works.
   function Backend_Name return String;

end A11ykit.Provider;
