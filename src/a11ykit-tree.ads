with A11y.Text_Lines;
with Ada.Containers.Vectors;

with A11y.Roles;

--  The accessibility tree a consumer builds and hands to A11ykit.Provider.
--
--  A screen reader needs a *hierarchy* -- window contains toolbar contains
--  button -- but a self-drawn UI naturally produces a *flat* list of drawn
--  regions, each with a rectangle and a role but no parent. Build infers the
--  hierarchy from geometry, which is exactly the structure the flat draw list
--  implies, so the consumer never has to track parentage by hand.
package A11ykit.Tree is

   --  A node addressed by its 1-based position in the tree's vector. Parent is
   --  the index of the containing node, or 0 for the root.
   type Node is record
      Node_Role   : A11ykit.Role := Role_Pane;
      Bounds      : Rectangle;
      Name        : UString;
      Description : UString;
      Node_State  : A11ykit.State;
      Parent      : Natural := 0;
   end record;

   --  What a node carries beyond its Node: kept apart, so a Node aggregate
   --  stays as it was.
   type Detail is record
      --  The role a host reports, where it is finer than Node_Role (a link,
      --  an image, a paragraph): Node_Role still decides what the node does.
      Has_Exact_Role : Boolean := False;
      Expandable, Expanded : Boolean := False;
      Exact_Role  : A11y.Roles.Role := A11y.Roles.Custom;
      --  The text the node shows, UTF-8, read by character, word, sentence
      --  or line; with the caret's offset in it in characters (-1: none)
      --  and a selected run [Selection_First, Selection_Last) (empty: none).
      Has_Content : Boolean := False;
      Content     : UString;
      Caret       : Integer := -1;
      Selection_First : Natural := 0;
      Selection_Last  : Natural := 0;
      Level       : Natural := 0;  --  A heading's level; 0 for none.
      Value       : UString;       --  The value shown, as a setting's.
      Lines       : A11y.Text_Lines.Line_Vectors.Vector;  --  Where the text's lines are; none: one.
   end record;

   package Node_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Node);

   package Detail_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Detail);

   package Index_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Positive);

   type Accessibility_Tree is record
      Nodes   : Node_Vectors.Vector;
      Focused : Natural := 0;  --  Index of the focused node, or 0 for none.
      --  The id each node is published under, by index; empty publishes each
      --  node under its index. A provider that keeps a node's id while nodes
      --  around it come and go fills it.
      Ids     : Index_Vectors.Vector;
      --  Each node's Detail, by index; a node past its end has the default.
      Details : Detail_Vectors.Vector;
   end record;

   --  The Detail of the node at Index.
   --
   --  @param Tree The tree.
   --  @param Index A node's index.
   --  @return Its Detail, or the default when the tree gives none.
   function Detail_Of (Tree : Accessibility_Tree; Index : Positive) return Detail is
     (if Index <= Tree.Details.Last_Index then Tree.Details (Index) else (others => <>));

   --  Build a tree from a flat node list by nesting nodes geometrically: each
   --  node's parent is the tightest other node whose rectangle contains it (the
   --  smallest-area container; ties broken by input order, so there are no
   --  cycles). Input order is preserved, so siblings keep their reading order,
   --  and the outermost node (the window) ends up as the root with Parent 0.
   --  Focused is set to the first node whose state is focused.
   --
   --  @param Flat Drawn regions in reading order, each with bounds and role.
   --  @return The same nodes with Parent filled in, plus the focused index.
   function Build (Flat : Node_Vectors.Vector) return Accessibility_Tree;

   --  The child indices of Parent_Index (0 for the roots) in reading order.
   --
   --  @param Tree The built tree.
   --  @param Parent_Index Parent node index, or 0 for top-level nodes.
   --  @return Child node indices, ascending.
   function Children_Of
     (Tree         : Accessibility_Tree;
      Parent_Index : Natural)
      return Index_Vectors.Vector;

   --  Tree with every node's name and description made valid UTF-8, each byte
   --  that does not begin a well-formed sequence replaced by U+FFFD. A name
   --  can arrive as raw bytes (a POSIX file name need not be UTF-8), and the
   --  hosts' accessibility interfaces take only valid text: a malformed D-Bus
   --  string disconnects the application from AT-SPI.
   --
   --  @param Tree The tree a consumer published.
   --  @return The same tree, its text valid UTF-8.
   function With_Valid_Text (Tree : Accessibility_Tree) return Accessibility_Tree;

   --  Text made valid UTF-8 as With_Valid_Text does.
   --
   --  @param Text Bytes meant as UTF-8.
   --  @return Text, each ill-formed byte replaced by U+FFFD.
   function Valid_UTF8 (Text : String) return String;

end A11ykit.Tree;
