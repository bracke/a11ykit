with A11y.Text_Lines;
with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with System;

with A11y.Geometry;
with A11y.Results;
with A11y.Roles;
with A11y.States;

--  The application's presence at the host's screen-reader service, in the
--  vocabulary of the A11y hierarchy: an application (or the toolkit it draws
--  with) hands over a tree of roles, rectangles, names and states, keeps the
--  service answered from its event loop, and takes back what the screen
--  reader asked it to do.
--
--  This is the A11y-facing form of the per-host provider: AT-SPI over D-Bus on
--  Linux, UI Automation on Windows, NSAccessibility on macOS. Where no host
--  service is reachable a published tree is still validated through the
--  semantic session model and the validating fallback backend.
--
--  Roles and states the host providers do not yet carry natively are
--  published as their nearest carried kind (a check box as a button, a menu
--  item as a button, a tab as a list item), so an application can
--  describe what it shows now and gain the finer role later without change.
package A11y.Hosts is

   subtype UString is Ada.Strings.Unbounded.Unbounded_String;

   --  One node of a published tree. Parent is the index of the containing
   --  node in the same tree, or 0 for the root.
   type Node is record
      Role        : A11y.Roles.Role := A11y.Roles.Group;
      Bounds      : A11y.Geometry.Rectangle := A11y.Geometry.Empty_Rectangle;
      Name        : UString;
      Description : UString;
      States      : A11y.States.State_Set := A11y.States.Empty_State_Set;
      Parent      : Natural := 0;
      --  The text a node shows (a paragraph, a heading), UTF-8, which a
      --  screen reader reads by character, word, sentence or line; with the
      --  caret's offset in it in characters (-1: none) and a selected run
      --  [Selection_First, Selection_Last) (empty: none).
      Has_Content : Boolean := False;
      Content     : UString;
      Caret       : Integer := -1;
      Selection_First : Natural := 0;
      Selection_Last  : Natural := 0;
      Level       : Natural := 0;  --  A heading's level, 1 outermost; 0 for none.
      Value       : UString;       --  The value shown, as a setting's.
      --  The lines the text is laid out in, in the coordinates of Bounds;
      --  none: one line, drawn in Bounds.
      Lines       : A11y.Text_Lines.Line_Vectors.Vector;
   end record;

   package Node_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Node);

   --  A tree in reading order, with the index of its focused node (0: none).
   type Tree is record
      Nodes   : Node_Vectors.Vector;
      Focused : Natural := 0;
   end record;

   --  Tree semantics for toolkits whose drawn regions are lists and list items.
   --  Set the root list value to Tree_Value and each visible row value to
   --  Tree_Row_Value in pre-order. Offscreen ancestors need no synthetic rows.
   type Branch_State is (Leaf, Collapsed, Expanded);
   subtype Tree_Depth is Positive range 1 .. 256;
   --  @return Toolkit detail for the enclosing list.
   function Tree_Value return UString;
   --  @param Depth One for a top-level row, increasing by one per ancestor.
   --  @param State Whether the row has children and is open.
   --  @return Toolkit detail consumed by Nested before publication.
   function Tree_Row_Value (Depth : Tree_Depth; State : Branch_State) return UString;

   --  A self-drawn surface's flat nodes, nested by their rectangles: each
   --  node's parent is the tightest other node whose rectangle encloses it
   --  (smallest area, ties to the earlier node, so there are no cycles). The
   --  nodes keep their order; Focused is the first node whose states hold
   --  Focused.
   --
   --  @param Flat Drawn regions in reading order; their Parent is ignored.
   --  @return The same nodes with Parent filled in, and the focused index.
   function Nested (Flat : Node_Vectors.Vector) return Tree;

   --  Is a host screen-reader service reachable, with the application
   --  registered at it?
   --
   --  @return False when no service runs or registration has not completed.
   function Available return Boolean;

   --  Is an assistive technology listening to this application? Cheap enough
   --  to ask on every frame: an application may publish less often while
   --  nobody listens, never not at all.
   --
   --  @return True when an assistive technology is listening.
   function Listening return Boolean;

   --  Begin the application's screen-reader session. Idempotent; the host
   --  registration itself may wait for the first published tree.
   procedure Start;

   --  End the session and release the host connection. Idempotent.
   procedure Stop;

   --  Make Item the application's published tree. The first node without a
   --  parent of each window is that window's root.
   --
   --  @param Item The tree to publish.
   procedure Publish (Item : Tree);

   --  Answer the screen reader through one of the application's own windows,
   --  where a host looks for it there: Window is the window's native handle,
   --  showing the tree's Top_Level-th node without a parent. A no-op where the
   --  host reaches the tree without a window.
   --
   --  @param Window The native window handle.
   --  @param Top_Level Which parentless node, in tree order, it shows.
   procedure Attach_Window (Window : System.Address; Top_Level : Positive := 1);

   --  Answer whatever the screen reader has asked since the last call, from
   --  the last published tree, without waiting. Call it on every pass of the
   --  event loop.
   procedure Service;

   --  Tell the screen reader the application's window gained (True) or lost
   --  (False) the keyboard focus.
   --
   --  @param Active True when it gained it.
   procedure Set_Active (Active : Boolean);

   --  What the screen reader asked: activate a node (as Enter or a
   --  double-click would), move the keyboard focus to it, or select it (as a
   --  single click would).
   type Request_Kind is (Activate_Request, Focus_Request, Select_Request);

   --  A request for the node at index Node of the last published tree, shown
   --  at Bounds.
   type Request is record
      Kind   : Request_Kind := Activate_Request;
      Node   : Natural := 0;
      Bounds : A11y.Geometry.Rectangle := A11y.Geometry.Empty_Rectangle;
   end record;

   --  The oldest request not yet taken. Call it from the event loop until it
   --  answers False.
   --
   --  @param Item The request.
   --  @return False when none is waiting.
   function Next_Request (Item : out Request) return Boolean;

   --  What the screen reader asked of a node's text (a node with Content):
   --  move the caret to First, or select the run [First, Last) of it, in
   --  characters; an empty run clears the selection.
   type Text_Request_Kind is (Set_Caret_Request, Select_Text_Request);

   type Text_Request is record
      Kind  : Text_Request_Kind := Set_Caret_Request;
      Node  : Natural := 0;  --  Its index in the last published tree.
      First : Natural := 0;
      Last  : Natural := 0;
   end record;

   --  The oldest text request not yet taken, kept apart from Next_Request's
   --  so that an application that takes only those loses none of them.
   --
   --  @param Item The request.
   --  @return False when none is waiting.
   function Next_Text_Request (Item : out Text_Request) return Boolean;

   --  How urgently an announcement is spoken: after what the screen reader
   --  is saying (Polite), or interrupting it (Assertive).
   type Urgency is (Polite, Assertive);

   --  Have the screen reader speak Message, UTF-8: something that changed
   --  without moving the focus, as a turned page or a finished search.
   --
   --  @param Message What to speak.
   --  @param Level How urgently.
   procedure Announce (Message : String; Level : Urgency := Polite);

   --  How the last Publish went: semantic validation and delivery to the
   --  host provider or the validating fallback.
   --
   --  @return The status of the last publication.
   function Last_Publish_Status return A11y.Results.Status_Code;

   --  How many semantic events the last Publish delivered.
   --
   --  @return The event count.
   function Last_Published_Event_Count return Natural;

   --  The backend that consumed the last Publish's events.
   --
   --  @return Its name.
   function Last_Publish_Backend_Name return String;

   --  The host accessibility technology this host's provider targets.
   --
   --  @return Its name, for diagnostics.
   function Backend_Name return String;

end A11y.Hosts;
