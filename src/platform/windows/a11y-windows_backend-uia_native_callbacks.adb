with A11y.Range_Controls;
with System.Address_To_Access_Conversions;
with Ada.Unchecked_Conversion;

with Ada.Strings.Unbounded;
with Ada.Strings.Wide_Wide_Unbounded;

with A11y.Windows_Backend.UIA_COM_Exports;
with A11y.Windows_Backend.UIA_Fragments;
with A11y.Windows_Backend.UIA_Public_Roots;
with A11y.Windows_Backend.UIA_Actions;
with A11y.Windows_Backend.UIA_ABI_Surface;
with A11y.Windows_Backend.UIA_Com_Providers;
with A11y.Windows_Backend.UIA_Mappings;
with A11y.Windows_Backend.UIA_Properties;
with A11y.Windows_Backend.UIA_Provider_Boundary;
with A11y.Windows_Backend.UIA_Surfaces;
with A11y.Windows_Backend.UIA_Values;
with A11y.Geometry;
with A11y.States;
with A11y.Native_Identity;
with A11y.Native_Requests;
with A11y.Node_Ids;
with A11y.Semantic_Snapshots;
with A11y.Text_Lines;
with A11y.UTF16_Text;
with A11y.Values;

package body A11y.Windows_Backend.UIA_Native_Callbacks is

   package Live renames A11y.Windows_Backend.UIA_COM_Live_Exports;
   package Native renames A11y.Windows_Backend.UIA_Native_Bridge;
   package Boundary renames A11y.Windows_Backend.UIA_Provider_Boundary;
   package Exports renames A11y.Windows_Backend.UIA_COM_Exports;
   package ABI renames A11y.Windows_Backend.UIA_ABI_Surface;
   package COM renames A11y.Windows_Backend.UIA_Com_Providers;
   package Object_Exports renames
     A11y.Windows_Backend.UIA_COM_Object_Exports;
   package Registry renames A11y.Windows_Backend.UIA_Provider_Registry;

   Native_Value_Kind_BSTR : constant Native.Native_UInt32 := 1;
   Native_Value_Kind_UInt32_SAFEARRAY : constant Native.Native_UInt32 := 2;
   Native_Value_Kind_UInt32 : constant Native.Native_UInt32 := 3;
   Native_Value_Kind_Boolean : constant Native.Native_UInt32 := 4;
   Native_Value_Kind_Not_Supported : constant Native.Native_UInt32 := 6;
   UIA_Bounding_Rectangle_Property_Id : constant Native.Native_UInt32 := 30_001;
   UIA_Control_Type_Property_Id : constant Native.Native_UInt32 := 30_003;
   UIA_Name_Property_Id : constant Native.Native_UInt32 := 30_005;
   UIA_Accelerator_Key_Property_Id : constant Native.Native_UInt32 := 30_006;
   UIA_Access_Key_Property_Id : constant Native.Native_UInt32 := 30_007;
   UIA_Has_Keyboard_Focus_Property_Id : constant Native.Native_UInt32 :=
     30_008;
   UIA_Is_Keyboard_Focusable_Property_Id : constant Native.Native_UInt32 :=
     30_009;
   UIA_Is_Enabled_Property_Id : constant Native.Native_UInt32 := 30_010;
   UIA_Automation_Id_Property_Id : constant Native.Native_UInt32 := 30_011;
   UIA_Help_Text_Property_Id : constant Native.Native_UInt32 := 30_013;
   UIA_Is_Password_Property_Id : constant Native.Native_UInt32 := 30_019;
   UIA_Is_Offscreen_Property_Id : constant Native.Native_UInt32 := 30_022;
   UIA_Orientation_Property_Id : constant Native.Native_UInt32 := 30_023;
   UIA_Is_Required_For_Form_Property_Id : constant Native.Native_UInt32 :=
     30_025;
   UIA_Position_In_Set_Property_Id : constant Native.Native_UInt32 := 30_152;
   UIA_Size_Of_Set_Property_Id : constant Native.Native_UInt32 := 30_153;
   UIA_Level_Property_Id : constant Native.Native_UInt32 := 30_154;
   UIA_Heading_Level_Property_Id : constant Native.Native_UInt32 := 30_173;
   UIA_Invoke_Pattern_Id : constant Native.Native_UInt32 := 10_000;
   UIA_Selection_Pattern_Id : constant Native.Native_UInt32 := 10_001;
   UIA_Value_Pattern_Id : constant Native.Native_UInt32 := 10_002;
   UIA_Range_Value_Pattern_Id : constant Native.Native_UInt32 := 10_003;
   UIA_Scroll_Pattern_Id : constant Native.Native_UInt32 := 10_004;
   UIA_Expand_Collapse_Pattern_Id : constant Native.Native_UInt32 := 10_005;
   UIA_Window_Pattern_Id : constant Native.Native_UInt32 := 10_009;
   UIA_Selection_Item_Pattern_Id : constant Native.Native_UInt32 := 10_010;
   UIA_Toggle_Pattern_Id : constant Native.Native_UInt32 := 10_015;
   UIA_Scroll_Item_Pattern_Id : constant Native.Native_UInt32 := 10_017;
   Native_Toggle_State : constant Native.Native_UInt32 := 1;
   Native_Expand_Collapse_State : constant Native.Native_UInt32 := 2;
   Max_UTF8_Copy          : constant Natural := 4_096;
   Max_UInt32_Array_Copy  : constant Natural := 32;

   type Frame_Words is
     array (Natural range 0 .. 7) of Native.Native_UInt64
   with Convention => C;

   type UTF8_Buffer_Words is
     array (Natural range 0 .. Max_UTF8_Copy - 1) of aliased Interfaces.C.char
   with Convention => C;

   type UInt32_Buffer_Words is
     array (Natural range 0 .. Max_UInt32_Array_Copy - 1)
       of aliased Native.Native_UInt32
   with Convention => C;

   package Frame_Conversions is
     new System.Address_To_Access_Conversions (Frame_Words);

   package UTF8_Buffer_Conversions is
     new System.Address_To_Access_Conversions (UTF8_Buffer_Words);

   package UInt32_Buffer_Conversions is
     new System.Address_To_Access_Conversions (UInt32_Buffer_Words);

   package Context_Conversions is
     new System.Address_To_Access_Conversions (Callback_Context);

   use type Native.Native_Int64;

   function To_Native_Int64 is new Ada.Unchecked_Conversion
     (Source => Native.Native_UInt64,
      Target => Native.Native_Int64);

   function To_Coordinate
     (Value : Native.Native_UInt64)
      return A11y.Geometry.Coordinate
   is
      Signed : constant Native.Native_Int64 := To_Native_Int64 (Value);
   begin
      return A11y.Geometry.Coordinate (Signed);
   exception
      when others =>
         return 0;
   end To_Coordinate;

   use type System.Address;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;
   use type A11y.Windows_Backend.UIA_Provider_Boundary.HRESULT_Status;
   use type A11y.Windows_Backend.UIA_Request_Router.Routed_Reply_Kind;
   use type A11y.Windows_Backend.UIA_ABI_Surface.UIA_ABI_Method;
   use type COM.Provider_Interface;
   use type A11y.Values.Value_Kind;
   use type Frame_Conversions.Object_Pointer;
   use type UTF8_Buffer_Conversions.Object_Pointer;
   use type UInt32_Buffer_Conversions.Object_Pointer;
   use type Context_Conversions.Object_Pointer;

   function Error_Code
     (Status : A11y.Results.Status_Code)
      return Native.Native_UInt32
   is
   begin
      return
        Native.Native_UInt32
          (Exports.HRESULT_Code (Boundary.HResult_For (Status)));
   exception
      when others =>
         return 16#8000_4005#;
   end Error_Code;

   function Pattern_From_Native
     (Native_Pattern : Native.Native_UInt32;
      Pattern        : out A11y.Windows_Backend.UIA_Actions.UIA_Pattern)
      return Boolean
   is
   begin
      case Native_Pattern is
         when UIA_Invoke_Pattern_Id =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Invoke;
         when UIA_Toggle_Pattern_Id =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Toggle;
         when UIA_Expand_Collapse_Pattern_Id =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Expand_Collapse;
         when UIA_Value_Pattern_Id =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Value;
         when UIA_Range_Value_Pattern_Id =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Range_Value;
         when UIA_Selection_Pattern_Id =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Selection;
         when UIA_Selection_Item_Pattern_Id =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Selection_Item;
         when UIA_Scroll_Pattern_Id | UIA_Scroll_Item_Pattern_Id =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Scroll_Item;
         when UIA_Window_Pattern_Id =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Window;
         when others =>
            Pattern := A11y.Windows_Backend.UIA_Actions.Invoke;
            return False;
      end case;

      return True;
   exception
      when others =>
         Pattern := A11y.Windows_Backend.UIA_Actions.Invoke;
         return False;
   end Pattern_From_Native;

   function Property_From_Native
     (Native_Property : Native.Native_UInt32;
      Property        : out A11y.Windows_Backend.UIA_Properties.Core_Property)
      return Boolean
   is
      package Props renames A11y.Windows_Backend.UIA_Properties;
   begin
      case Native_Property is
         when UIA_Name_Property_Id =>
            Property := Props.Name;
         when UIA_Control_Type_Property_Id =>
            Property := Props.Control_Type;
         when UIA_Automation_Id_Property_Id =>
            Property := Props.Automation_Id;
         when UIA_Help_Text_Property_Id =>
            Property := Props.Help_Text;
         when UIA_Accelerator_Key_Property_Id | UIA_Access_Key_Property_Id =>
            Property := Props.Keyboard_Shortcut;
         when UIA_Orientation_Property_Id =>
            Property := Props.Orientation;
         when UIA_Position_In_Set_Property_Id =>
            Property := Props.Position_In_Set;
         when UIA_Size_Of_Set_Property_Id =>
            Property := Props.Size_Of_Set;
         when UIA_Level_Property_Id =>
            Property := Props.Hierarchical_Level;
         when UIA_Heading_Level_Property_Id =>
            Property := Props.Heading_Level;
         when UIA_Is_Enabled_Property_Id =>
            Property := Props.Is_Enabled;
         when UIA_Has_Keyboard_Focus_Property_Id =>
            Property := Props.Has_Keyboard_Focus;
         when UIA_Is_Keyboard_Focusable_Property_Id =>
            Property := Props.Is_Keyboard_Focusable;
         when UIA_Is_Offscreen_Property_Id =>
            Property := Props.Is_Offscreen;
         when UIA_Is_Password_Property_Id =>
            Property := Props.Is_Password;
         when UIA_Is_Required_For_Form_Property_Id =>
            Property := Props.Is_Required_For_Form;
         when UIA_Bounding_Rectangle_Property_Id =>
            Property := Props.Bounding_Rectangle;
         when others =>
            Property := Props.Name;
            return False;
      end case;

      return True;
   exception
      when others =>
         Property := A11y.Windows_Backend.UIA_Properties.Name;
         return False;
   end Property_From_Native;

   function Native_Control_Type_Id
     (Control_Type : A11y.Windows_Backend.UIA_Mappings.UIA_Control_Type)
      return Native.Native_UInt32
   is
   begin
      return
        (case Control_Type is
           when A11y.Windows_Backend.UIA_Mappings.Button => 50_000,
           when A11y.Windows_Backend.UIA_Mappings.Check_Box => 50_002,
           when A11y.Windows_Backend.UIA_Mappings.Combo_Box => 50_003,
           when A11y.Windows_Backend.UIA_Mappings.Edit => 50_004,
           when A11y.Windows_Backend.UIA_Mappings.Hyperlink => 50_005,
           when A11y.Windows_Backend.UIA_Mappings.Image => 50_006,
           when A11y.Windows_Backend.UIA_Mappings.List_Item => 50_007,
           when A11y.Windows_Backend.UIA_Mappings.List => 50_008,
           when A11y.Windows_Backend.UIA_Mappings.Menu => 50_009,
           when A11y.Windows_Backend.UIA_Mappings.Menu_Bar => 50_010,
           when A11y.Windows_Backend.UIA_Mappings.Menu_Item => 50_011,
           when A11y.Windows_Backend.UIA_Mappings.Progress_Bar => 50_012,
           when A11y.Windows_Backend.UIA_Mappings.Radio_Button => 50_013,
           when A11y.Windows_Backend.UIA_Mappings.Scroll_Bar => 50_014,
           when A11y.Windows_Backend.UIA_Mappings.Slider => 50_015,
           when A11y.Windows_Backend.UIA_Mappings.Spinner => 50_016,
           when A11y.Windows_Backend.UIA_Mappings.Status_Bar => 50_017,
           when A11y.Windows_Backend.UIA_Mappings.Tab => 50_018,
           when A11y.Windows_Backend.UIA_Mappings.Tab_Item => 50_019,
           when A11y.Windows_Backend.UIA_Mappings.Text => 50_020,
           when A11y.Windows_Backend.UIA_Mappings.Tool_Bar => 50_021,
           when A11y.Windows_Backend.UIA_Mappings.Tool_Tip => 50_022,
           when A11y.Windows_Backend.UIA_Mappings.Tree => 50_023,
           when A11y.Windows_Backend.UIA_Mappings.Tree_Item => 50_024,
           when A11y.Windows_Backend.UIA_Mappings.Custom => 50_025,
           when A11y.Windows_Backend.UIA_Mappings.Data_Item => 50_029,
           when A11y.Windows_Backend.UIA_Mappings.Header_Item => 50_035,
           when A11y.Windows_Backend.UIA_Mappings.Window => 50_032,
           when A11y.Windows_Backend.UIA_Mappings.Pane => 50_033,
           when A11y.Windows_Backend.UIA_Mappings.Table => 50_036,
           when A11y.Windows_Backend.UIA_Mappings.Separator => 50_038);
   exception
      when others =>
         return 50_025;
   end Native_Control_Type_Id;

   --  One snapshot answers for every node of the published tree, from the
   --  metadata of the node it is pointed at. Before a request is answered,
   --  point it at the node of the provider the request came to, so a child
   --  is answered as itself and not refused as "not the root".
   function Node_Of
     (View          : Context_Conversions.Object_Pointer;
      Session_Code  : Native.Native_UInt64;
      Provider_Code : Native.Native_UInt64)
      return A11y.Node_Ids.Node_Id
   is
      Registered : A11y.Windows_Backend.UIA_Provider_Registry.Provider_Record_Snapshot;
      Result     : A11y.Results.Result;
   begin
      if Session_Code = 0
        or else Provider_Code = 0
        or else Session_Code > Native.Native_UInt64 (Natural'Last)
        or else Provider_Code > Native.Native_UInt64 (Natural'Last)
      then
         return A11y.Node_Ids.No_Node;
      end if;
      A11y.Windows_Backend.UIA_Provider_Registry.Resolve_Provider
        (View.Registry.all,
         A11y.Native_Identity.From_Natural (Natural (Session_Code)),
         A11y.Windows_Backend.UIA_Provider_Registry.From_Natural (Natural (Provider_Code)),
         Registered,
         Result);
      return
        (if A11y.Results.Succeeded (Result) then Registered.Provider.Node
         else A11y.Node_Ids.No_Node);
   exception
      when others =>
         return A11y.Node_Ids.No_Node;
   end Node_Of;

   --  The states of the element the snapshot is pointed at: its own node's
   --  when the snapshot answers per node, the snapshot's otherwise.
   function Element_States (View : Context_Conversions.Object_Pointer) return A11y.States.State_Set is
      Metadata : constant A11y.Semantic_Snapshots.Node_Metadata :=
        (if View.Snapshots.Properties.Use_Node_Metadata
         then A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, View.Snapshots.Properties.Id)
         else (others => <>));
   begin
      if View.Snapshots.Properties.Use_Node_Metadata and then Metadata.Present then
         return A11y.States.Derive (Metadata.States, Metadata.Role, Metadata.Capabilities);
      end if;
      return A11y.States.Derive
        (View.Snapshots.Properties.States, View.Snapshots.Properties.Role, View.Snapshots.Properties.Capabilities);
   end Element_States;

   procedure Retarget
     (Frame   : access constant Native.Native_UInt64;
      Context : System.Address)
   is
      View       : Context_Conversions.Object_Pointer;
      Frame_View : Frame_Conversions.Object_Pointer;
      Node       : A11y.Node_Ids.Node_Id;
   begin
      if Frame = null or else Context = System.Null_Address then
         return;
      end if;
      View := Context_Conversions.To_Pointer (Context);
      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if View = null
        or else Frame_View = null
        or else View.Registry = null
        or else View.Snapshots = null
        or else not View.Snapshots.Properties.Use_Node_Metadata
      then
         return;
      end if;
      Node := Node_Of (View, Frame_View (0), Frame_View (1));
      if A11y.Node_Ids.Is_Valid (Node)
        and then A11y.Semantic_Snapshots.Has_Node (View.Snapshots.Properties.Nodes, Node)
      then
         View.Snapshots.Properties.Id := Node;
         View.Snapshots.Fragment.Node := Node;
         View.Snapshots.Action_Node := Node;
         View.Snapshots.Relation_Source := Node;
         --  Whether it is selected is asked of it, not of the focused one.
         View.Snapshots.Selection.Item := Node;
         --  What can be done to it, and its states, are the element's own.
         declare
            Metadata : constant A11y.Semantic_Snapshots.Node_Metadata :=
              A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Node);
         begin
            if Metadata.Present then
               View.Snapshots.Actions :=
                 A11y.Windows_Backend.UIA_Actions.Default_Actions
                   (Metadata.Role, Metadata.States, Metadata.Capabilities);
               View.Snapshots.Action_States := Metadata.States;
            end if;
         end;
      end if;
   exception
      when others =>
         null;
   end Retarget;

   --  The published node a text request's Frame names, if it shows text.
   function Text_Node
     (Frame   : access constant Native.Native_UInt64;
      Context : System.Address)
      return A11y.Node_Ids.Node_Id
   is
      View       : Context_Conversions.Object_Pointer;
      Frame_View : Frame_Conversions.Object_Pointer;
      Node       : A11y.Node_Ids.Node_Id;
   begin
      if Frame = null or else Context = System.Null_Address then
         return A11y.Node_Ids.No_Node;
      end if;
      View := Context_Conversions.To_Pointer (Context);
      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if View = null
        or else Frame_View = null
        or else View.Registry = null
        or else View.Snapshots = null
        or else not View.Snapshots.Properties.Use_Node_Metadata
      then
         return A11y.Node_Ids.No_Node;
      end if;
      Node := Node_Of (View, Frame_View (0), Frame_View (1));
      if A11y.Node_Ids.Is_Valid (Node)
        and then A11y.Semantic_Snapshots.Has_Node (View.Snapshots.Properties.Nodes, Node)
        and then A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Node).Has_Content
      then
         return Node;
      end if;
      return A11y.Node_Ids.No_Node;
   exception
      when others =>
         return A11y.Node_Ids.No_Node;
   end Text_Node;

   Max_Text_Copy : constant Natural := 65_536;

   type Text_Bytes is array (Natural range 0 .. Max_Text_Copy - 1) of aliased Interfaces.C.char
   with Convention => C;

   package Text_Bytes_Conversions is new System.Address_To_Access_Conversions (Text_Bytes);

   function Copy_Text_Callback
     (Frame    : access constant Native.Native_UInt64;
      Buffer   : System.Address;
      Capacity : Native.Native_UInt32;
      Used     : access Native.Native_UInt32;
      Caret    : access Native.Native_UInt32;
      First    : access Native.Native_UInt32;
      Last     : access Native.Native_UInt32;
      Context  : System.Address)
      return Native.Native_UInt32
   is
      Node : constant A11y.Node_Ids.Node_Id := Text_Node (Frame, Context);
   begin
      if Used = null or else Caret = null or else First = null or else Last = null then
         return 0;
      end if;
      Used.all := 0;
      Caret.all := 0;
      First.all := 0;
      Last.all := 0;
      if not A11y.Node_Ids.Is_Valid (Node) or else Buffer = System.Null_Address then
         return 0;
      end if;
      declare
         View     : constant Context_Conversions.Object_Pointer :=
           Context_Conversions.To_Pointer (Context);
         Metadata : constant A11y.Semantic_Snapshots.Node_Metadata :=
           A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Node);
         Room     : constant Natural :=
           (if Capacity < Native.Native_UInt32 (Max_Text_Copy) then Natural (Capacity) else Max_Text_Copy);
         Text     : constant String := A11y.UTF16_Text.UTF8_Prefix (Metadata.Content, Room);
         Target   : constant Text_Bytes_Conversions.Object_Pointer :=
           Text_Bytes_Conversions.To_Pointer (Buffer);
      begin
         for Index in Text'Range loop
            Target (Index - Text'First) := Interfaces.C.char (Text (Index));
         end loop;
         Used.all := Native.Native_UInt32 (Text'Length);
         Caret.all :=
           (if Metadata.Caret >= 0
            then Native.Native_UInt32 (A11y.UTF16_Text.To_UTF16 (Metadata.Content, Metadata.Caret) + 1)
            else 0);
         First.all :=
           Native.Native_UInt32 (A11y.UTF16_Text.To_UTF16 (Metadata.Content, Metadata.Selection_First));
         Last.all := Native.Native_UInt32 (A11y.UTF16_Text.To_UTF16 (Metadata.Content, Metadata.Selection_Last));
         return 1;
      end;
   exception
      when others =>
         return 0;
   end Copy_Text_Callback;

   type Line_Starts is array (Natural range 0 .. A11y.Text_Lines.Max_Lines - 1) of aliased Native.Native_UInt32
   with Convention => C;
   type Line_Rects is array (Natural range 0 .. 4 * A11y.Text_Lines.Max_Lines - 1) of aliased Interfaces.C.double
   with Convention => C;
   package Line_Starts_Conversions is new System.Address_To_Access_Conversions (Line_Starts);
   package Line_Rects_Conversions is new System.Address_To_Access_Conversions (Line_Rects);

   function Copy_Lines_Callback
     (Frame    : access constant Native.Native_UInt64;
      Starts   : System.Address;
      Rects    : System.Address;
      Capacity : Native.Native_UInt32;
      Context  : System.Address)
      return Native.Native_UInt32
   is
      Node : constant A11y.Node_Ids.Node_Id := Text_Node (Frame, Context);
   begin
      if not A11y.Node_Ids.Is_Valid (Node) or else Starts = System.Null_Address or else Rects = System.Null_Address
      then
         return 0;
      end if;
      declare
         View     : constant Context_Conversions.Object_Pointer := Context_Conversions.To_Pointer (Context);
         Metadata : constant A11y.Semantic_Snapshots.Node_Metadata :=
           A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Node);
         Room     : constant Natural :=
           (if Capacity > Native.Native_UInt32 (A11y.Text_Lines.Max_Lines) then A11y.Text_Lines.Max_Lines
            else Natural (Capacity));
         First    : constant Line_Starts_Conversions.Object_Pointer := Line_Starts_Conversions.To_Pointer (Starts);
         Box      : constant Line_Rects_Conversions.Object_Pointer := Line_Rects_Conversions.To_Pointer (Rects);
         Count    : Natural := 0;
      begin
         for L of Metadata.Lines loop
            exit when Count = Room;
            First (Count) := Native.Native_UInt32 (A11y.UTF16_Text.To_UTF16 (Metadata.Content, L.First));
            Box (4 * Count) := Interfaces.C.double (L.Bounds.Origin.X);
            Box (4 * Count + 1) := Interfaces.C.double (L.Bounds.Origin.Y);
            Box (4 * Count + 2) := Interfaces.C.double (L.Bounds.Extent.Width);
            Box (4 * Count + 3) := Interfaces.C.double (L.Bounds.Extent.Height);
            Count := Count + 1;
         end loop;
         return Native.Native_UInt32 (Count);
      end;
   exception
      when others =>
         return 0;
   end Copy_Lines_Callback;

   function Select_Text_Callback
     (Frame   : access constant Native.Native_UInt64;
      First   : Native.Native_UInt32;
      Last    : Native.Native_UInt32;
      Context : System.Address)
      return Native.Native_UInt32
   is
      Node : constant A11y.Node_Ids.Node_Id := Text_Node (Frame, Context);
   begin
      if not A11y.Node_Ids.Is_Valid (Node)
        or else First > Native.Native_UInt32 (Natural'Last)
        or else Last > Native.Native_UInt32 (Natural'Last)
      then
         return 0;
      end if;
      declare
         View    : constant Context_Conversions.Object_Pointer :=
           Context_Conversions.To_Pointer (Context);
         Content : constant Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String :=
           A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Node).Content;
         From    : constant Natural := A11y.UTF16_Text.From_UTF16 (Content, Natural (First));
         To      : constant Natural := A11y.UTF16_Text.From_UTF16 (Content, Natural (Last));
      begin
         if To > From then
            A11y.Native_Requests.Push ((A11y.Native_Requests.Select_Text, Node, From, To));
         else
            A11y.Native_Requests.Push ((A11y.Native_Requests.Set_Caret, Node, From, From));
         end if;
         return 1;
      end;
   exception
      when others =>
         return 0;
   end Select_Text_Callback;

   function Dispatch_Interface_Frame_Callback
     (Frame   : access constant Native.Native_UInt64;
      Context : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Request_Frame : Live.ABI_Interface_Frame;
      Reply : Boundary.Boundary_Reply;
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if Frame_View = null then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Request_Frame :=
        (Session_Code      => Frame_View (0),
         Provider_Code     => Frame_View (1),
         Object_Token_Code => Frame_View (2),
         Interface_Code    => Interfaces.Unsigned_32 (Frame_View (3)),
         Method_Code       => Interfaces.Unsigned_32 (Frame_View (4)),
         Direction_Code    => Interfaces.Unsigned_32 (Frame_View (5)),
         Point_X           => To_Coordinate (Frame_View (6)),
         Point_Y           => To_Coordinate (Frame_View (7)));

      Reply :=
        Live.Dispatch_Interface_Frame_Access
          (Context_View.Object_Table.all,
           Request_Frame,
           Context_View.Registry.all,
           Context_View.Snapshots,
           Context_View.Last_Report);

      Context_View.Dispatched := True;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code :=
        Exports.HRESULT_Code (Reply.HResult);

      --  An invoke or a focus the screen reader asked for is the
      --  application's to carry out: hand it over, for the element asked.
      if Reply.HResult = Boundary.S_OK then
         if Request_Frame.Method_Code
              = A11y.Windows_Backend.UIA_ABI_Surface.Method_Code
                  (A11y.Windows_Backend.UIA_ABI_Surface.Invoke_Provider_Invoke)
         then
            A11y.Native_Requests.Push
              ((A11y.Native_Requests.Activate, Context_View.Snapshots.Properties.Id, others => <>));
         elsif Request_Frame.Method_Code
              = A11y.Windows_Backend.UIA_ABI_Surface.Method_Code
                  (A11y.Windows_Backend.UIA_ABI_Surface.Selection_Item_Provider_Select)
         then
            --  Selecting an item is what a single click does -- not an
            --  activation, which would open it.
            A11y.Native_Requests.Push
              ((A11y.Native_Requests.Select_Item, Context_View.Snapshots.Properties.Id, others => <>));
         elsif Request_Frame.Method_Code
              = A11y.Windows_Backend.UIA_ABI_Surface.Method_Code
                  (A11y.Windows_Backend.UIA_ABI_Surface.Fragment_Set_Focus)
         then
            A11y.Native_Requests.Push
              ((A11y.Native_Requests.Focus, Context_View.Snapshots.Properties.Id, others => <>));
         end if;
      end if;
      return Native.Native_UInt32 (Context_View.Last_HResult_Code);
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Dispatch_Interface_Frame_Callback;

   function Copy_Property_Value_Callback
     (Frame           : access constant Native.Native_UInt64;
      Native_Property : Native.Native_UInt32;
      Value_Kind      : access Native.Native_UInt32;
      UTF8_Buffer     : System.Address;
      UTF8_Capacity   : Native.Native_UInt32;
      UTF8_Used       : access Native.Native_UInt32;
      Context         : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Buffer_View : UTF8_Buffer_Conversions.Object_Pointer;
      Request_Frame : Live.ABI_Interface_Frame;
      Report : Live.ABI_Interface_Frame_Report;
      Reply : Boundary.Boundary_Reply;
      Property : A11y.Windows_Backend.UIA_Properties.Core_Property;
      Request : A11y.Windows_Backend.UIA_Request_Router.Request;
      Routed : A11y.Windows_Backend.UIA_Request_Router.Routed_Reply;
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else Value_Kind = null
        or else UTF8_Used = null
        or else UTF8_Buffer = System.Null_Address
        or else UTF8_Capacity = 0
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Value_Kind.all := 0;
      UTF8_Used.all := 0;
      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      Buffer_View := UTF8_Buffer_Conversions.To_Pointer (UTF8_Buffer);
      if Frame_View = null or else Buffer_View = null then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Request_Frame :=
        (Session_Code      => Frame_View (0),
         Provider_Code     => Frame_View (1),
         Object_Token_Code => Frame_View (2),
         Interface_Code    => Interfaces.Unsigned_32 (Frame_View (3)),
         Method_Code       => Interfaces.Unsigned_32 (Frame_View (4)),
         Direction_Code    => Interfaces.Unsigned_32 (Frame_View (5)),
         Point_X           => 0,
         Point_Y           => 0);
      Reply :=
        Live.Dispatch_Interface_Frame_Access
          (Context_View.Object_Table.all,
           Request_Frame,
           Context_View.Registry.all,
           Context_View.Snapshots,
           Report);

      Context_View.Dispatched := True;
      Context_View.Last_Report := Report;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Reply.HResult);

      if Reply.HResult /= Boundary.S_OK then
         return Native.Native_UInt32 (Context_View.Last_HResult_Code);
      elsif not Property_From_Native (Native_Property, Property)
      then
         Value_Kind.all := Native_Value_Kind_Not_Supported;
         return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
      end if;

      Request.Kind := A11y.Windows_Backend.UIA_Request_Router.Property_Query;
      Request.Property := Property;
      Routed :=
        A11y.Windows_Backend.UIA_Request_Router.Dispatch
          (Request, Context_View.Snapshots.all);
      Context_View.Last_Status := Routed.Status;
      if A11y.Results.Failed ((Status => Routed.Status)) then
         Context_View.Last_HResult_Code :=
           Exports.HRESULT_Code (Boundary.HResult_For (Routed.Status));
         return Native.Native_UInt32 (Context_View.Last_HResult_Code);
      end if;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Boundary.S_OK);

      case Routed.Kind is
         when A11y.Windows_Backend.UIA_Request_Router.Property_String =>
            declare
               Text : constant String :=
                 Ada.Strings.Unbounded.To_String (Routed.Text);
               Capacity : constant Natural :=
                 Natural'Min (Natural (UTF8_Capacity), Max_UTF8_Copy);
               Copy_Length : constant Natural :=
                 Natural'Min (Text'Length, Capacity);
            begin
               if Text'Length > Capacity then
                  return Error_Code (A11y.Results.Resource_Limit);
               end if;

               if Copy_Length > 0 then
                  for Index in 0 .. Copy_Length - 1 loop
                     Buffer_View (Index) :=
                       Interfaces.C.char'Val
                         (Character'Pos (Text (Text'First + Index)));
                  end loop;
               end if;
               Value_Kind.all := Native_Value_Kind_BSTR;
               UTF8_Used.all := Native.Native_UInt32 (Copy_Length);
               return Native.Native_UInt32
                 (Exports.HRESULT_Code (Boundary.S_OK));
            end;
         when A11y.Windows_Backend.UIA_Request_Router.Property_Empty_String =>
            Value_Kind.all := Native_Value_Kind_BSTR;
            UTF8_Used.all := 0;
            return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
         when A11y.Windows_Backend.UIA_Request_Router.Property_Integer =>
            if Routed.Integer_Item < 0 then
               return Error_Code (A11y.Results.Invalid_Argument);
            end if;
            Value_Kind.all := Native_Value_Kind_UInt32;
            UTF8_Used.all := Native.Native_UInt32 (Routed.Integer_Item);
            return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
         when A11y.Windows_Backend.UIA_Request_Router.Property_Boolean =>
            Value_Kind.all := Native_Value_Kind_Boolean;
            UTF8_Used.all := (if Routed.Boolean_Item then 1 else 0);
            return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
         when A11y.Windows_Backend.UIA_Request_Router.Property_Control_Type =>
            Value_Kind.all := Native_Value_Kind_UInt32;
            UTF8_Used.all :=
              Native_Control_Type_Id (Routed.Control_Type);
            return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
         when A11y.Windows_Backend.UIA_Request_Router.Property_Not_Supported =>
            Value_Kind.all := Native_Value_Kind_Not_Supported;
            return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
         when others =>
            Value_Kind.all := Native_Value_Kind_Not_Supported;
            return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
      end case;
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Copy_Property_Value_Callback;

   function Copy_Runtime_Id_Callback
     (Frame      : access constant Native.Native_UInt64;
      Value_Kind : access Native.Native_UInt32;
      Items      : System.Address;
      Capacity   : Native.Native_UInt32;
      Used       : access Native.Native_UInt32;
      Context    : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Buffer_View : UInt32_Buffer_Conversions.Object_Pointer;
      Request_Frame : Live.ABI_Interface_Frame;
      Report : Live.ABI_Interface_Frame_Report;
      Reply : Boundary.Boundary_Reply;
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else Value_Kind = null
        or else Used = null
        or else Items = System.Null_Address
        or else Capacity < 3
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Value_Kind.all := 0;
      Used.all := 0;
      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      Buffer_View := UInt32_Buffer_Conversions.To_Pointer (Items);
      if Frame_View = null or else Buffer_View = null then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Request_Frame :=
        (Session_Code      => Frame_View (0),
         Provider_Code     => Frame_View (1),
         Object_Token_Code => Frame_View (2),
         Interface_Code    => Interfaces.Unsigned_32 (Frame_View (3)),
         Method_Code       => Interfaces.Unsigned_32 (Frame_View (4)),
         Direction_Code    => Interfaces.Unsigned_32 (Frame_View (5)),
         Point_X           => 0,
         Point_Y           => 0);
      Reply :=
        Live.Dispatch_Interface_Frame_Access
          (Context_View.Object_Table.all,
           Request_Frame,
           Context_View.Registry.all,
           Context_View.Snapshots,
           Report);

      Context_View.Dispatched := True;
      Context_View.Last_Report := Report;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Reply.HResult);

      if Reply.HResult /= Boundary.S_OK then
         return Native.Native_UInt32 (Context_View.Last_HResult_Code);
      elsif Reply.Routed /= A11y.Windows_Backend.UIA_Request_Router.Runtime_Id
      then
         return Error_Code (A11y.Results.Unsupported_Property);
      end if;

      Buffer_View (0) :=
        Native.Native_UInt32 (Reply.Payload.Id.Session_Component);
      Buffer_View (1) :=
        Native.Native_UInt32 (Reply.Payload.Id.Root_Component);
      Buffer_View (2) :=
        Native.Native_UInt32 (Reply.Payload.Id.Node_Component);
      Value_Kind.all := Native_Value_Kind_UInt32_SAFEARRAY;
      Used.all := 3;
      return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Copy_Runtime_Id_Callback;

   function Copy_Bounding_Rectangle_Callback
     (Frame   : access constant Native.Native_UInt64;
      Left    : access Interfaces.C.double;
      Top     : access Interfaces.C.double;
      Width   : access Interfaces.C.double;
      Height  : access Interfaces.C.double;
      Context : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Request_Frame : Live.ABI_Interface_Frame;
      Report : Live.ABI_Interface_Frame_Report;
      Reply : Boundary.Boundary_Reply;
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else Left = null
        or else Top = null
        or else Width = null
        or else Height = null
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Left.all := 0.0;
      Top.all := 0.0;
      Width.all := 0.0;
      Height.all := 0.0;
      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if Frame_View = null then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Request_Frame :=
        (Session_Code      => Frame_View (0),
         Provider_Code     => Frame_View (1),
         Object_Token_Code => Frame_View (2),
         Interface_Code    => Interfaces.Unsigned_32 (Frame_View (3)),
         Method_Code       => Interfaces.Unsigned_32 (Frame_View (4)),
         Direction_Code    => Interfaces.Unsigned_32 (Frame_View (5)),
         Point_X           => 0,
         Point_Y           => 0);
      Reply :=
        Live.Dispatch_Interface_Frame_Access
          (Context_View.Object_Table.all,
           Request_Frame,
           Context_View.Registry.all,
           Context_View.Snapshots,
           Report);

      Context_View.Dispatched := True;
      Context_View.Last_Report := Report;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Reply.HResult);

      if Reply.HResult /= Boundary.S_OK then
         return Native.Native_UInt32 (Context_View.Last_HResult_Code);
      elsif Reply.Routed /=
        A11y.Windows_Backend.UIA_Request_Router.Property_Rectangle
      then
         return Error_Code (A11y.Results.Unsupported_Property);
      end if;

      Left.all := Interfaces.C.double (Reply.Payload.Bounds.Origin.X);
      Top.all := Interfaces.C.double (Reply.Payload.Bounds.Origin.Y);
      Width.all := Interfaces.C.double (Reply.Payload.Bounds.Extent.Width);
      Height.all := Interfaces.C.double (Reply.Payload.Bounds.Extent.Height);
      return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Copy_Bounding_Rectangle_Callback;

   function Copy_Boolean_Callback
     (Frame   : access constant Native.Native_UInt64;
      Value   : access Native.Native_UInt32;
      Context : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Request_Frame : Live.ABI_Interface_Frame;
      Report : Live.ABI_Interface_Frame_Report;
      Reply : Boundary.Boundary_Reply;
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else Value = null
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Value.all := 0;
      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if Frame_View = null then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Request_Frame :=
        (Session_Code      => Frame_View (0),
         Provider_Code     => Frame_View (1),
         Object_Token_Code => Frame_View (2),
         Interface_Code    => Interfaces.Unsigned_32 (Frame_View (3)),
         Method_Code       => Interfaces.Unsigned_32 (Frame_View (4)),
         Direction_Code    => Interfaces.Unsigned_32 (Frame_View (5)),
         Point_X           => 0,
         Point_Y           => 0);
      Reply :=
        Live.Dispatch_Interface_Frame_Access
          (Context_View.Object_Table.all,
           Request_Frame,
           Context_View.Registry.all,
           Context_View.Snapshots,
           Report);

      Context_View.Dispatched := True;
      Context_View.Last_Report := Report;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Reply.HResult);

      if Reply.HResult /= Boundary.S_OK then
         return Native.Native_UInt32 (Context_View.Last_HResult_Code);
      elsif Reply.Routed /=
        A11y.Windows_Backend.UIA_Request_Router.Selection_Boolean
      then
         return Error_Code (A11y.Results.Unsupported_Property);
      end if;

      --  Whether this element is selected is its own state; the selection
      --  snapshot follows only the focused item.
      if Request_Frame.Method_Code
           = ABI.Method_Code (ABI.Selection_Item_Provider_Get_Is_Selected)
        and then Context_View.Snapshots.Properties.Use_Node_Metadata
      then
         Value.all := (if Element_States (Context_View) (A11y.States.Selected) then 1 else 0);
         return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
      end if;

      Value.all := (if Reply.Payload.Boolean_Item then 1 else 0);
      return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Copy_Boolean_Callback;

   function Check_Pattern_Supported_Callback
     (Frame          : access constant Native.Native_UInt64;
      Native_Pattern : Native.Native_UInt32;
      Supported      : access Native.Native_UInt32;
      Context        : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Request_Frame : Live.ABI_Interface_Frame;
      Report : Live.ABI_Interface_Frame_Report;
      Reply : Boundary.Boundary_Reply;
      Pattern : A11y.Windows_Backend.UIA_Actions.UIA_Pattern;
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else Supported = null
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Supported.all := 0;
      if not Pattern_From_Native (Native_Pattern, Pattern) then
         return Error_Code (A11y.Results.Unsupported_Capability);
      end if;

      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if Frame_View = null then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Request_Frame :=
        (Session_Code      => Frame_View (0),
         Provider_Code     => Frame_View (1),
         Object_Token_Code => Frame_View (2),
         Interface_Code    => Interfaces.Unsigned_32 (Frame_View (3)),
         Method_Code       => Interfaces.Unsigned_32 (Frame_View (4)),
         Direction_Code    => 0,
         Point_X           => 0,
         Point_Y           => 0);
      Reply :=
        Live.Dispatch_Interface_Frame_Access
          (Context_View.Object_Table.all,
           Request_Frame,
           Context_View.Registry.all,
           Context_View.Snapshots,
           Report);

      Context_View.Dispatched := True;
      Context_View.Last_Report := Report;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Reply.HResult);

      if Reply.HResult /= Boundary.S_OK then
         return Native.Native_UInt32 (Context_View.Last_HResult_Code);
      elsif Reply.Routed /= A11y.Windows_Backend.UIA_Request_Router.Pattern_Set
      then
         return Error_Code (A11y.Results.Unsupported_Property);
      end if;

      Supported.all := (if Reply.Payload.Patterns (Pattern) then 1 else 0);
      return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Check_Pattern_Supported_Callback;

   function Copy_Pattern_State_Callback
     (Frame             : access constant Native.Native_UInt64;
      Native_State_Kind : Native.Native_UInt32;
      State             : access Native.Native_UInt32;
      Context           : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Request_Frame : Live.ABI_Interface_Frame;
      Report : Live.ABI_Interface_Frame_Report;
      Reply : Boundary.Boundary_Reply;
      Effective_States : A11y.States.State_Set;
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else State = null
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      State.all := 0;
      if Native_State_Kind not in
        Native_Toggle_State | Native_Expand_Collapse_State
      then
         return Error_Code (A11y.Results.Unsupported_Property);
      end if;

      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if Frame_View = null then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Request_Frame :=
        (Session_Code      => Frame_View (0),
         Provider_Code     => Frame_View (1),
         Object_Token_Code => Frame_View (2),
         Interface_Code    => Interfaces.Unsigned_32 (Frame_View (3)),
         Method_Code       => Interfaces.Unsigned_32 (Frame_View (4)),
         Direction_Code    => 0,
         Point_X           => 0,
         Point_Y           => 0);
      Reply :=
        Live.Dispatch_Interface_Frame_Access
          (Context_View.Object_Table.all,
           Request_Frame,
           Context_View.Registry.all,
           Context_View.Snapshots,
           Report);

      Context_View.Dispatched := True;
      Context_View.Last_Report := Report;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Reply.HResult);

      if Reply.HResult /= Boundary.S_OK then
         return Native.Native_UInt32 (Context_View.Last_HResult_Code);
      end if;

      Effective_States := Element_States (Context_View);

      if Native_State_Kind = Native_Toggle_State then
         if Effective_States (A11y.States.Indeterminate) then
            State.all := 2;
         elsif Effective_States (A11y.States.Checked) then
            State.all := 1;
         else
            State.all := 0;
         end if;
      elsif Effective_States (A11y.States.Expanded) then
         State.all := 1;
      else
         State.all := 0;
      end if;

      return Native.Native_UInt32 (Exports.HRESULT_Code (Boundary.S_OK));
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Copy_Pattern_State_Callback;

   function Published_Range
     (View : Context_Conversions.Object_Pointer;
      Frame : Frame_Conversions.Object_Pointer) return A11y.Range_Controls.Descriptor
   is
      Node : constant A11y.Node_Ids.Node_Id := Node_Of (View, Frame (0), Frame (1));
   begin
      if View.Snapshots.Properties.Use_Node_Metadata and then A11y.Node_Ids.Is_Valid (Node) then
         return A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Node).Numeric;
      end if;
      return (others => <>);
   end Published_Range;

   function Dispatch_Range_Value_Set_Callback
     (Frame   : access constant Native.Native_UInt64;
      Value   : Interfaces.C.double;
      Context : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Session : A11y.Native_Identity.Backend_Session_Id :=
        A11y.Native_Identity.No_Session;
      Provider : Registry.Provider_Id := Registry.No_Provider;
      Token : Object_Exports.COM_Object_Token := Object_Exports.No_COM_Object;
      Requested : COM.Provider_Interface := COM.Unsupported_Interface;
      Method : ABI.UIA_ABI_Method := ABI.IUnknown_Query_Interface;
      Decode_Result : A11y.Results.Result;
      Query_Report : Live.Interface_Query_Report;
      Request : Boundary.Boundary_Request;
      Reply : Boundary.Boundary_Reply;
      Native_Value : constant Long_Float := Long_Float (Value);
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if Frame_View = null
        or else Frame_View (0) > Native.Native_UInt64 (Natural'Last)
        or else Frame_View (1) > Native.Native_UInt64 (Natural'Last)
        or else Frame_View (2) > Native.Native_UInt64 (Natural'Last)
        or else Frame_View (5) /= 0
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Session :=
        A11y.Native_Identity.From_Natural (Natural (Frame_View (0)));
      Provider := Registry.From_Natural (Natural (Frame_View (1)));
      Token := Object_Exports.From_Natural (Natural (Frame_View (2)));
      if not A11y.Native_Identity.Is_Valid (Session)
        or else not Registry.Is_Valid (Provider)
        or else not Object_Exports.Is_Valid (Token)
      then
         return Error_Code (A11y.Results.Node_Unavailable);
      end if;

      Requested :=
        Live.Interface_From_Code
          (Interfaces.Unsigned_32 (Frame_View (3)), Decode_Result);
      if A11y.Results.Failed (Decode_Result) then
         return Error_Code (Decode_Result.Status);
      elsif Requested /= COM.Raw_Element_Provider_Simple then
         return Error_Code (A11y.Results.Unsupported_Capability);
      end if;

      Method :=
        ABI.Method_From_Code
          (Interfaces.Unsigned_32 (Frame_View (4)), Decode_Result);
      if A11y.Results.Failed (Decode_Result) then
         return Error_Code (Decode_Result.Status);
      elsif Method /= ABI.Range_Value_Provider_Set_Value then
         return Error_Code (A11y.Results.Unsupported_Capability);
      end if;

      Live.Query_Interface
        (Context_View.Object_Table.all,
         Token,
         Session,
         Provider,
         Requested,
         Query_Report);
      if not Query_Report.Object_Resolved
        or else not Query_Report.Query.Supported
        or else not Query_Report.Reference.Present
      then
         return Error_Code (Query_Report.Status);
      end if;

      declare
         D : constant A11y.Range_Controls.Descriptor := Published_Range (Context_View, Frame_View);
      begin
         if D.Id /= 0 then
            return (if A11y.Range_Controls.Submit (D, Native_Value) then 0
                    else Error_Code (A11y.Results.Invalid_Argument));
         end if;
      end;

      Request.Kind := Boundary.Set_Value;
      Request.Has_Native_Identity := True;
      Request.Native_Node_Component :=
        Query_Report.Object_Report.Descriptor.Native_Node_Component;
      if Context_View.Snapshots.Value.Metadata.Current.Kind =
        A11y.Values.Integer_Value
        and then Native_Value >= Long_Float (Long_Long_Integer'First)
        and then Native_Value <= Long_Float (Long_Long_Integer'Last)
      then
         declare
            Integer_Value : constant Long_Long_Integer :=
              Long_Long_Integer (Native_Value);
         begin
            if Long_Float (Integer_Value) = Native_Value then
               Request.Requested_Value := A11y.Values.Integer (Integer_Value);
            else
               Request.Requested_Value := A11y.Values.Floating (Native_Value);
            end if;
         end;
      else
         Request.Requested_Value := A11y.Values.Floating (Native_Value);
      end if;

      Reply :=
        Boundary.Dispatch_Registered_Native_Request
          (Context_View.Registry.all,
           Session,
           Provider,
           Requested,
           Request,
           Context_View.Snapshots.all);

      Context_View.Dispatched := True;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Reply.HResult);
      return Native.Native_UInt32 (Context_View.Last_HResult_Code);
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Dispatch_Range_Value_Set_Callback;

   function Copy_Range_Value_Query_Callback
     (Frame         : access constant Native.Native_UInt64;
      Numeric_Value : access Interfaces.C.double;
      Boolean_Value : access Native.Native_UInt32;
      Context       : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Session : A11y.Native_Identity.Backend_Session_Id :=
        A11y.Native_Identity.No_Session;
      Provider : Registry.Provider_Id := Registry.No_Provider;
      Token : Object_Exports.COM_Object_Token := Object_Exports.No_COM_Object;
      Requested : COM.Provider_Interface := COM.Unsupported_Interface;
      Method : ABI.UIA_ABI_Method := ABI.IUnknown_Query_Interface;
      Decode_Result : A11y.Results.Result;
      Query_Report : Live.Interface_Query_Report;
      Request : Boundary.Boundary_Request;
      Reply : Boundary.Boundary_Reply;
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else Numeric_Value = null
        or else Boolean_Value = null
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Numeric_Value.all := 0.0;
      Boolean_Value.all := 0;
      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if Frame_View = null
        or else Frame_View (0) > Native.Native_UInt64 (Natural'Last)
        or else Frame_View (1) > Native.Native_UInt64 (Natural'Last)
        or else Frame_View (2) > Native.Native_UInt64 (Natural'Last)
        or else Frame_View (5) /= 0
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Session :=
        A11y.Native_Identity.From_Natural (Natural (Frame_View (0)));
      Provider := Registry.From_Natural (Natural (Frame_View (1)));
      Token := Object_Exports.From_Natural (Natural (Frame_View (2)));
      if not A11y.Native_Identity.Is_Valid (Session)
        or else not Registry.Is_Valid (Provider)
        or else not Object_Exports.Is_Valid (Token)
      then
         return Error_Code (A11y.Results.Node_Unavailable);
      end if;

      Requested :=
        Live.Interface_From_Code
          (Interfaces.Unsigned_32 (Frame_View (3)), Decode_Result);
      if A11y.Results.Failed (Decode_Result) then
         return Error_Code (Decode_Result.Status);
      elsif Requested /= COM.Raw_Element_Provider_Simple then
         return Error_Code (A11y.Results.Unsupported_Capability);
      end if;

      Method :=
        ABI.Method_From_Code
          (Interfaces.Unsigned_32 (Frame_View (4)), Decode_Result);
      if A11y.Results.Failed (Decode_Result) then
         return Error_Code (Decode_Result.Status);
      end if;

      Live.Query_Interface
        (Context_View.Object_Table.all,
         Token,
         Session,
         Provider,
         Requested,
         Query_Report);
      if not Query_Report.Object_Resolved
        or else not Query_Report.Query.Supported
        or else not Query_Report.Reference.Present
      then
         return Error_Code (Query_Report.Status);
      end if;

      Request.Kind := Boundary.Get_Value;
      Request.Has_Native_Identity := True;
      Request.Native_Node_Component :=
        Query_Report.Object_Report.Descriptor.Native_Node_Component;
      case Method is
         when ABI.Range_Value_Provider_Get_Value =>
            Request.Value :=
              A11y.Windows_Backend.UIA_Values.Current_Value;
         when ABI.Range_Value_Provider_Get_Is_Read_Only =>
            Request.Value :=
              A11y.Windows_Backend.UIA_Values.Is_Read_Only;
         when ABI.Range_Value_Provider_Get_Maximum =>
            Request.Value :=
              A11y.Windows_Backend.UIA_Values.Maximum_Value;
         when ABI.Range_Value_Provider_Get_Minimum =>
            Request.Value :=
              A11y.Windows_Backend.UIA_Values.Minimum_Value;
         when ABI.Range_Value_Provider_Get_Large_Change =>
            Request.Value :=
              A11y.Windows_Backend.UIA_Values.Large_Increment;
         when ABI.Range_Value_Provider_Get_Small_Change =>
            Request.Value :=
              A11y.Windows_Backend.UIA_Values.Small_Increment;
         when others =>
            return Error_Code (A11y.Results.Unsupported_Capability);
      end case;

      declare
         D : constant A11y.Range_Controls.Descriptor := Published_Range (Context_View, Frame_View);
      begin
         if D.Id /= 0 then
            if Method = ABI.Range_Value_Provider_Get_Is_Read_Only then
               Boolean_Value.all := (if D.Writable then 0 else 1);
            else
               Numeric_Value.all := Interfaces.C.double
                 (Natural'(case Method is
                     when ABI.Range_Value_Provider_Get_Minimum => D.Minimum,
                     when ABI.Range_Value_Provider_Get_Maximum => D.Maximum,
                     when ABI.Range_Value_Provider_Get_Value => D.Current,
                     when others => D.Step));
            end if;
            return 0;
         end if;
      end;

      Reply :=
        Boundary.Dispatch_Registered_Native_Request
          (Context_View.Registry.all,
           Session,
           Provider,
           Requested,
           Request,
           Context_View.Snapshots.all);

      Context_View.Dispatched := True;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Reply.HResult);
      if Reply.HResult /= Boundary.S_OK then
         return Native.Native_UInt32 (Context_View.Last_HResult_Code);
      elsif Method = ABI.Range_Value_Provider_Get_Is_Read_Only then
         if Reply.Routed /=
           A11y.Windows_Backend.UIA_Request_Router.Value_Boolean
         then
            return Error_Code (A11y.Results.Unsupported_Property);
         end if;
         Boolean_Value.all := (if Reply.Payload.Boolean_Item then 1 else 0);
      else
         if Reply.Routed /=
           A11y.Windows_Backend.UIA_Request_Router.Value_Float
         then
            return Error_Code (A11y.Results.Unsupported_Property);
         end if;
         Numeric_Value.all := Interfaces.C.double (Reply.Payload.Float_Item);
      end if;

      return Native.Native_UInt32 (Context_View.Last_HResult_Code);
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Copy_Range_Value_Query_Callback;

   function Copy_Window_Query_Callback
     (Frame   : access constant Native.Native_UInt64;
      Value   : access Native.Native_UInt32;
      Context : System.Address)
      return Native.Native_UInt32
   is
      Context_View : constant Context_Conversions.Object_Pointer :=
        Context_Conversions.To_Pointer (Context);
      Frame_View : Frame_Conversions.Object_Pointer;
      Session : A11y.Native_Identity.Backend_Session_Id :=
        A11y.Native_Identity.No_Session;
      Provider : Registry.Provider_Id := Registry.No_Provider;
      Token : Object_Exports.COM_Object_Token := Object_Exports.No_COM_Object;
      Requested : COM.Provider_Interface := COM.Unsupported_Interface;
      Method : ABI.UIA_ABI_Method := ABI.IUnknown_Query_Interface;
      Decode_Result : A11y.Results.Result;
      Query_Report : Live.Interface_Query_Report;
      Request : Boundary.Boundary_Request;
      Reply : Boundary.Boundary_Reply;
   begin
      Retarget (Frame, Context);
      if Frame = null
        or else Value = null
        or else Context = System.Null_Address
        or else Context_View = null
        or else Context_View.Object_Table = null
        or else Context_View.Registry = null
        or else Context_View.Snapshots = null
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Value.all := 0;
      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if Frame_View = null
        or else Frame_View (0) > Native.Native_UInt64 (Natural'Last)
        or else Frame_View (1) > Native.Native_UInt64 (Natural'Last)
        or else Frame_View (2) > Native.Native_UInt64 (Natural'Last)
        or else Frame_View (5) /= 0
      then
         return Error_Code (A11y.Results.Invalid_Argument);
      end if;

      Session :=
        A11y.Native_Identity.From_Natural (Natural (Frame_View (0)));
      Provider := Registry.From_Natural (Natural (Frame_View (1)));
      Token := Object_Exports.From_Natural (Natural (Frame_View (2)));
      if not A11y.Native_Identity.Is_Valid (Session)
        or else not Registry.Is_Valid (Provider)
        or else not Object_Exports.Is_Valid (Token)
      then
         return Error_Code (A11y.Results.Node_Unavailable);
      end if;

      Requested :=
        Live.Interface_From_Code
          (Interfaces.Unsigned_32 (Frame_View (3)), Decode_Result);
      if A11y.Results.Failed (Decode_Result) then
         return Error_Code (Decode_Result.Status);
      elsif Requested /= COM.Raw_Element_Provider_Simple then
         return Error_Code (A11y.Results.Unsupported_Capability);
      end if;

      Method :=
        ABI.Method_From_Code
          (Interfaces.Unsigned_32 (Frame_View (4)), Decode_Result);
      if A11y.Results.Failed (Decode_Result) then
         return Error_Code (Decode_Result.Status);
      end if;

      Live.Query_Interface
        (Context_View.Object_Table.all,
         Token,
         Session,
         Provider,
         Requested,
         Query_Report);
      if not Query_Report.Object_Resolved
        or else not Query_Report.Query.Supported
        or else not Query_Report.Reference.Present
      then
         return Error_Code (Query_Report.Status);
      end if;

      Request.Kind := Boundary.Get_Surface;
      Request.Has_Native_Identity := True;
      Request.Native_Node_Component :=
        Query_Report.Object_Report.Descriptor.Native_Node_Component;
      case Method is
         when ABI.Window_Provider_Get_Can_Maximize =>
            Request.Surface :=
              A11y.Windows_Backend.UIA_Surfaces.Can_Resize;
         when ABI.Window_Provider_Get_Can_Minimize =>
            Request.Surface :=
              A11y.Windows_Backend.UIA_Surfaces.Is_Top_Level;
         when ABI.Window_Provider_Get_Is_Modal =>
            Request.Surface :=
              A11y.Windows_Backend.UIA_Surfaces.Is_Modal;
         when ABI.Window_Provider_Get_Window_Visual_State =>
            Request.Surface :=
              A11y.Windows_Backend.UIA_Surfaces.Is_Maximized;
         when ABI.Window_Provider_Get_Window_Interaction_State =>
            Request.Surface :=
              A11y.Windows_Backend.UIA_Surfaces.Is_Active;
         when others =>
            return Error_Code (A11y.Results.Unsupported_Capability);
      end case;

      Reply :=
        Boundary.Dispatch_Registered_Native_Request
          (Context_View.Registry.all,
           Session,
           Provider,
           Requested,
           Request,
           Context_View.Snapshots.all);

      Context_View.Dispatched := True;
      Context_View.Last_Status := Reply.Status;
      Context_View.Last_HResult_Code := Exports.HRESULT_Code (Reply.HResult);
      if Reply.HResult /= Boundary.S_OK then
         return Native.Native_UInt32 (Context_View.Last_HResult_Code);
      elsif Reply.Routed /=
        A11y.Windows_Backend.UIA_Request_Router.Surface_Boolean
      then
         return Error_Code (A11y.Results.Unsupported_Property);
      end if;

      case Method is
         when ABI.Window_Provider_Get_Window_Visual_State =>
            -- UIA WindowVisualState: Normal=0, Maximized=1, Minimized=2.
            if Context_View.Snapshots.Surface.Metadata.State.Maximized then
               Value.all := 1;
            elsif Context_View.Snapshots.Surface.Metadata.State.Minimized then
               Value.all := 2;
            else
               Value.all := 0;
            end if;
         when ABI.Window_Provider_Get_Window_Interaction_State =>
            -- UIA WindowInteractionState: Running=0, ReadyForUserInteraction=2.
            Value.all := (if Reply.Payload.Boolean_Item then 2 else 0);
         when others =>
            Value.all := (if Reply.Payload.Boolean_Item then 1 else 0);
      end case;

      return Native.Native_UInt32 (Context_View.Last_HResult_Code);
   exception
      when others =>
         if Context /= System.Null_Address
           and then Context_Conversions.To_Pointer (Context) /= null
         then
            Context_Conversions.To_Pointer (Context).Last_Status :=
              A11y.Results.Internal_Error;
            Context_Conversions.To_Pointer (Context).Last_HResult_Code :=
              16#8000_4005#;
         end if;
         return 16#8000_4005#;
   end Copy_Window_Query_Callback;

   procedure Ensure_Export
     (Context  : in out Callback_Context;
      Node     : Natural;
      Provider : out Interfaces.Unsigned_64;
      Object   : out Interfaces.Unsigned_64)
   is
      Report : A11y.Windows_Backend.UIA_Public_Roots.Public_Root_Export_Report;
   begin
      Provider := 0;
      Object := 0;
      if Node not in Context.Exports'Range
        or else Context.Registry = null
        or else Context.Object_Table = null
        or else Context.Snapshots = null
      then
         return;
      end if;

      if Context.Exports (Node).Provider = 0 then
         A11y.Windows_Backend.UIA_Public_Roots.Export_Public_Root
           (Context.Registry.all,
            Context.Object_Table.all,
            Context.Snapshots.Fragment.Session,
            Context.Snapshots.Fragment.Fragment_Root,
            A11y.Node_Ids.From_Natural (Node),
            Report);
         --  Only the root is a fragment root, so a child's report says
         --  that interface is missing; what an element needs is the object
         --  and its fragment interface.
         if not Report.Object_Exported
           or else not Report.Fragment_Interface_Queryable
           or else not A11y.Windows_Backend.UIA_Provider_Registry.Is_Valid (Report.Provider)
         then
            return;
         end if;
         Context.Exports (Node) :=
           (Provider =>
              Native.Native_UInt64 (A11y.Windows_Backend.UIA_Provider_Registry.To_Natural (Report.Provider)),
            Object   =>
              Native.Native_UInt64
                (A11y.Windows_Backend.UIA_COM_Object_Exports.To_Natural (Report.Object_Export.Token)));
      end if;

      Provider := Context.Exports (Node).Provider;
      Object := Context.Exports (Node).Object;
   exception
      when others =>
         Provider := 0;
         Object := 0;
   end Ensure_Export;

   function Navigation_Callback
     (Frame           : access constant Native.Native_UInt64;
      Direction       : Native.Native_UInt32;
      Target_Provider : access Native.Native_UInt64;
      Target_Object   : access Native.Native_UInt64;
      Context         : System.Address)
      return Native.Native_UInt32
   is
      package Fragments renames A11y.Windows_Backend.UIA_Fragments;

      View       : Context_Conversions.Object_Pointer;
      Frame_View : Frame_Conversions.Object_Pointer;
      Node       : A11y.Node_Ids.Node_Id;
      Target     : A11y.Node_Ids.Node_Id := A11y.Node_Ids.No_Node;

      function Window_Of (Item : A11y.Node_Ids.Node_Id) return Natural is
        (if A11y.Node_Ids.To_Natural (Item) in View.Window_Of'Range
         then View.Window_Of (A11y.Node_Ids.To_Natural (Item)) else 0);

      --  A window's own node: the root of its fragment.
      function Is_Window (Item : A11y.Node_Ids.Node_Id) return Boolean is
        (A11y.Node_Ids.Is_Valid (Item) and then Window_Of (Item) = A11y.Node_Ids.To_Natural (Item));

      function Step (From : A11y.Node_Ids.Node_Id; Way : Fragments.Navigate_Direction)
        return A11y.Node_Ids.Node_Id
      is
         Reply : Fragments.Fragment_Reply;
      begin
         View.Snapshots.Fragment.Node := From;
         Reply := Fragments.Navigate (View.Snapshots.Fragment, Way);
         return (if Reply.Found then Reply.Node else A11y.Node_Ids.No_Node);
      end Step;
   begin
      if Frame = null
        or else Target_Provider = null
        or else Target_Object = null
        or else Context = System.Null_Address
      then
         return 16#8007_0057#;  --  E_INVALIDARG
      end if;
      Target_Provider.all := 0;
      Target_Object.all := 0;

      View := Context_Conversions.To_Pointer (Context);
      Frame_View := Frame_Conversions.To_Pointer (Frame.all'Address);
      if View = null
        or else Frame_View = null
        or else View.Registry = null
        or else View.Object_Table = null
        or else View.Snapshots = null
        or else Direction > 6
      then
         return 16#8007_0057#;
      end if;

      Node := Node_Of (View, Frame_View (0), Frame_View (1));
      if not A11y.Node_Ids.Is_Valid (Node) then
         return 0;
      end if;

      case Direction is
         when 0 =>
            if not Is_Window (Node) then
               Target := Step (Node, Fragments.Parent);
            end if;
         when 1 | 2 =>
            --  Another window's node sits among the first window's children
            --  in the tree; skip it.
            Target := Step (Node, (if Direction = 1 then Fragments.First_Child else Fragments.Last_Child));
            while Is_Window (Target) loop
               Target :=
                 Step (Target, (if Direction = 1 then Fragments.Next_Sibling else Fragments.Previous_Sibling));
            end loop;
         when 3 | 4 =>
            if not Is_Window (Node) then
               Target := Step (Node, (if Direction = 3 then Fragments.Next_Sibling else Fragments.Previous_Sibling));
               while Is_Window (Target) loop
                  Target :=
                    Step (Target, (if Direction = 3 then Fragments.Next_Sibling else Fragments.Previous_Sibling));
               end loop;
            end if;
         when 5 =>
            --  The focused element, if it is in the asking element's window.
            Target := View.Snapshots.Fragment.Focused_Node;
            if A11y.Node_Ids.Is_Valid (Target) and then Window_Of (Target) /= Window_Of (Node) then
               Target := A11y.Node_Ids.No_Node;
            end if;
         when others =>
            --  The element at the point Frame carries, in the window's client
            --  coordinates: the smallest of the window's elements holding it.
            declare
               function Signed (Value : Native.Native_UInt64) return Long_Long_Integer is
                 (if Value > Native.Native_UInt64 (Long_Long_Integer'Last)
                  then Long_Long_Integer (Value - Native.Native_UInt64 (Long_Long_Integer'Last) - 1)
                       - Long_Long_Integer'Last - 1
                  else Long_Long_Integer (Value));
               X : constant Long_Long_Integer := Signed (Frame_View (3));
               Y : constant Long_Long_Integer := Signed (Frame_View (4));
               Window : constant Natural := Window_Of (Node);
               Best_Area : Long_Long_Integer := Long_Long_Integer'Last;
            begin
               for Index in View.Window_Of'Range loop
                  --  The table is by published id (A11ykit.Stable_Ids): an id
                  --  not in the tree, a gap among them, holds 0.
                  if View.Window_Of (Index) = Window and then Window /= 0 then
                     declare
                        Box : constant A11y.Geometry.Rectangle := View.Snapshots.Fragment.Bounds (Index);
                        Left : constant Long_Long_Integer := Long_Long_Integer (Box.Origin.X);
                        Top  : constant Long_Long_Integer := Long_Long_Integer (Box.Origin.Y);
                        W    : constant Long_Long_Integer := Long_Long_Integer (Box.Extent.Width);
                        H    : constant Long_Long_Integer := Long_Long_Integer (Box.Extent.Height);
                     begin
                        if W > 0 and then H > 0
                          and then X >= Left and then X < Left + W
                          and then Y >= Top and then Y < Top + H
                          and then W * H < Best_Area
                        then
                           Best_Area := W * H;
                           Target := A11y.Node_Ids.From_Natural (Index);
                        end if;
                     end;
                  end if;
               end loop;
            end;
      end case;

      if A11y.Node_Ids.Is_Valid (Target) then
         Ensure_Export (View.all, A11y.Node_Ids.To_Natural (Target), Target_Provider.all, Target_Object.all);
      end if;
      return 0;
   exception
      when others =>
         return 16#8000_4005#;
   end Navigation_Callback;

end A11y.Windows_Backend.UIA_Native_Callbacks;
