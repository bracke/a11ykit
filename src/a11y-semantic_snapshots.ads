with A11y.Text_Lines;
with Ada.Containers.Vectors;
with Ada.Strings.Wide_Wide_Unbounded;

with A11y.Capabilities;
with A11y.Node_Ids;
with A11y.Nodes;
with A11y.Properties;
with A11y.Results;
with A11y.Roles;
with A11y.Range_Controls;
with A11y.States;

package A11y.Semantic_Snapshots is

   type Node_Metadata is record
      Present      : Boolean := False;
      Role         : A11y.Roles.Role := A11y.Roles.Custom;
      Name         : A11y.Properties.String_Property;
      Visible_Title : A11y.Properties.String_Property;
      Description  : A11y.Properties.String_Property;
      Help_Text    : A11y.Properties.String_Property;
      Placeholder  : A11y.Properties.String_Property;
      Value_Text   : A11y.Properties.String_Property;
      Numeric : A11y.Range_Controls.Descriptor;
      Protected_Value_Text : Boolean := False;
      Bounds       : A11y.Properties.Rectangle_Property;
      Semantic_Identifier : A11y.Properties.String_Property;
      Keyboard_Shortcut : A11y.Properties.String_Property;
      Locale       : A11y.Properties.String_Property;
      Orientation  : A11y.Properties.String_Property;
      Landmark     : A11y.Properties.String_Property;
      States       : A11y.States.State_Set := A11y.States.Empty_State_Set;
      Capabilities : A11y.Capabilities.Capability_Set :=
        A11y.Capabilities.Empty_Capability_Set;
      Exposure     : A11y.Nodes.Exposure_Policy := A11y.Nodes.Expose_Node;
      Heading_Level : Natural := 0;
      --  A heading's level, 1 for the outermost; 0 when it has none.
      Has_Content  : Boolean := False;
      Content      : Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String;
      --  The text a node shows, for a screen reader to read by character,
      --  word, sentence or line; with the caret's offset in it (-1: none) and
      --  a selected run [Selection_First, Selection_Last) (empty: none).
      Caret        : Integer := -1;
      Selection_First : Natural := 0;
      Selection_Last  : Natural := 0;
      --  The lines the content is laid out in, in the coordinates of Bounds;
      --  none: one line, drawn in Bounds.
      Lines        : A11y.Text_Lines.Line_Vectors.Vector;
   end record;

   type Node_Metadata_Entry is record
      Node     : A11y.Node_Ids.Node_Id := A11y.Node_Ids.No_Node;
      Metadata : Node_Metadata;
   end record;

   package Node_Metadata_Vectors is new Ada.Containers.Vectors
     (Index_Type   => Positive,
      Element_Type => Node_Metadata_Entry);

   type Semantic_Snapshot is private;

   function Node_Count (Snapshot : Semantic_Snapshot) return Natural;

   function Has_Node
     (Snapshot : Semantic_Snapshot;
      Node     : A11y.Node_Ids.Node_Id)
      return Boolean;

   function Metadata
     (Snapshot : Semantic_Snapshot;
      Node     : A11y.Node_Ids.Node_Id)
      return Node_Metadata;

   procedure Set_Node
     (Snapshot     : in out Semantic_Snapshot;
      Node         : A11y.Node_Ids.Node_Id;
      Role         : A11y.Roles.Role;
      Name         : String;
      Description  : String;
      States       : A11y.States.State_Set;
      Capabilities : A11y.Capabilities.Capability_Set;
      Exposure     : A11y.Nodes.Exposure_Policy;
      Result       : out A11y.Results.Result);

   procedure Set_Node
     (Snapshot     : in out Semantic_Snapshot;
      Node         : A11y.Node_Ids.Node_Id;
      Role         : A11y.Roles.Role;
      Name         : String;
      States       : A11y.States.State_Set;
      Capabilities : A11y.Capabilities.Capability_Set;
      Exposure     : A11y.Nodes.Exposure_Policy;
      Result       : out A11y.Results.Result);

   procedure Set_Node
     (Snapshot     : in out Semantic_Snapshot;
      Node         : A11y.Node_Ids.Node_Id;
      Role         : A11y.Roles.Role;
      Name         : String;
      Description  : String;
      Help_Text    : A11y.Properties.String_Property;
      Placeholder  : A11y.Properties.String_Property;
      Value_Text   : A11y.Properties.String_Property;
      Protected_Value_Text : Boolean;
      Bounds       : A11y.Properties.Rectangle_Property;
      Semantic_Identifier : A11y.Properties.String_Property;
      Visible_Title : A11y.Properties.String_Property;
      Keyboard_Shortcut : A11y.Properties.String_Property;
      Locale       : A11y.Properties.String_Property;
      Orientation  : A11y.Properties.String_Property;
      Landmark     : A11y.Properties.String_Property;
      States       : A11y.States.State_Set;
      Capabilities : A11y.Capabilities.Capability_Set;
      Exposure     : A11y.Nodes.Exposure_Policy;
      Result       : out A11y.Results.Result);

   procedure Set_Node
     (Snapshot     : in out Semantic_Snapshot;
      Node         : A11y.Node_Ids.Node_Id;
      Role         : A11y.Roles.Role;
      Name         : String;
      Description  : String;
      Help_Text    : A11y.Properties.String_Property;
      Placeholder  : A11y.Properties.String_Property;
      Value_Text   : A11y.Properties.String_Property;
      Protected_Value_Text : Boolean;
      Bounds       : A11y.Properties.Rectangle_Property;
      States       : A11y.States.State_Set;
      Capabilities : A11y.Capabilities.Capability_Set;
      Exposure     : A11y.Nodes.Exposure_Policy;
      Result       : out A11y.Results.Result);

   procedure Set_Node
     (Snapshot     : in out Semantic_Snapshot;
      Node         : A11y.Node_Ids.Node_Id;
      Role         : A11y.Roles.Role;
      Name         : String;
      Description  : String;
      Help_Text    : A11y.Properties.String_Property;
      Placeholder  : A11y.Properties.String_Property;
      Value_Text   : A11y.Properties.String_Property;
      Protected_Value_Text : Boolean;
      States       : A11y.States.State_Set;
      Capabilities : A11y.Capabilities.Capability_Set;
      Exposure     : A11y.Nodes.Exposure_Policy;
      Result       : out A11y.Results.Result);

   --  Give Node, already set, its text, caret and selection, in code points.
   --
   --  @param Snapshot The snapshot.
   --  @param Node The node.
   --  @param Content Its text.
   --  @param Caret The caret's offset, or -1 for none.
   --  @param Selection_First The first selected offset.
   --  @param Selection_Last The offset past the selection; empty for none.
   --  @param Result Invalid_Range for offsets past the text, Node_Unavailable
   --  for a node not set.
   procedure Set_Content
     (Snapshot        : in out Semantic_Snapshot;
      Node            : A11y.Node_Ids.Node_Id;
      Content         : Wide_Wide_String;
      Caret           : Integer;
      Selection_First : Natural;
      Selection_Last  : Natural;
      Result          : out A11y.Results.Result);

   --  Give Node, already set and with content, the lines it is laid out in.
   --
   --  @param Snapshot The snapshot.
   --  @param Node The node.
   --  @param Lines Its lines, A11y.Text_Lines.Valid for its content.
   --  @param Result Invalid_Range for lines not valid for its content,
   --  Node_Unavailable for a node not set.
   procedure Set_Lines
     (Snapshot : in out Semantic_Snapshot;
      Node     : A11y.Node_Ids.Node_Id;
      Lines    : A11y.Text_Lines.Line_Vectors.Vector;
      Result   : out A11y.Results.Result);

   --  Give Node, already set, a heading level (0: none).
   --
   --  @param Snapshot The snapshot.
   --  @param Node The node.
   --  @param Level The level.
   --  @param Result Node_Unavailable for a node not set.
   procedure Set_Heading_Level
     (Snapshot : in out Semantic_Snapshot;
      Node     : A11y.Node_Ids.Node_Id;
      Level    : Natural;
      Result   : out A11y.Results.Result);

   procedure Clear_Node
     (Snapshot : in out Semantic_Snapshot;
      Node     : A11y.Node_Ids.Node_Id;
      Result   : out A11y.Results.Result);

   function Validate_Node
     (Snapshot : Semantic_Snapshot;
      Node     : A11y.Node_Ids.Node_Id)
      return A11y.Results.Result;

private
   function Slot_Of (Node : A11y.Node_Ids.Node_Id) return Natural is
     (A11y.Node_Ids.To_Natural (Node));

   type Semantic_Snapshot is record
      Nodes : Node_Metadata_Vectors.Vector;
   end record;

end A11y.Semantic_Snapshots;
