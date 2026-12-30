with A11y.Range_Controls;
with System.Address_To_Access_Conversions;

with Ada.Strings.Unbounded;
with Ada.Strings.Wide_Wide_Unbounded;
with Interfaces.C;

with A11y.MacOS_Backend.NSAccessibility_Actions;
with A11y.MacOS_Backend.NSAccessibility_Hierarchy;
with A11y.MacOS_Backend.NSAccessibility_Mappings;
with A11y.MacOS_Backend.NSAccessibility_Properties;
with A11y.MacOS_Backend.NSAccessibility_Provider_Boundary;
with A11y.Element_Actions;
with A11y.Geometry;
with A11y.Native_Identity;
with A11y.Native_Requests;
with A11y.Node_Ids;
with A11y.Relations;
with A11y.Semantic_Snapshots;
with A11y.Text_Lines;
with A11y.UTF16_Text;

package body A11y.MacOS_Backend.NSAccessibility_Native_Callbacks is

   package ABI renames A11y.MacOS_Backend.NSAccessibility_ABI_Surface;
   package Native renames A11y.MacOS_Backend.NSAccessibility_Native_Bridge;
   package Router renames A11y.MacOS_Backend.NSAccessibility_Request_Router;
   package Properties renames
     A11y.MacOS_Backend.NSAccessibility_Properties;
   package Actions renames A11y.MacOS_Backend.NSAccessibility_Actions;

   Native_Value_None : constant Native.Native_UInt32 := 0;
   Native_Value_Attribute_Array : constant Native.Native_UInt32 := 1;
   Native_Value_Action_Array : constant Native.Native_UInt32 := 2;
   Native_Value_UTF8_String : constant Native.Native_UInt32 := 3;
   Native_Value_Boolean : constant Native.Native_UInt32 := 4;
   Native_Value_Integer : constant Native.Native_UInt32 := 5;
   Native_Value_Role : constant Native.Native_UInt32 := 6;
   Native_Value_Rectangle : constant Native.Native_UInt32 := 7;
   --  A node's text: UTF-8, with the caret plus one (0: none) and the
   --  selected run, in UTF-16 code units, as three items.
   Native_Value_Text : constant Native.Native_UInt32 := 8;
   --  A node's lines: how many, then for each its first UTF-16 code unit and
   --  its left, top, width and height in the node's coordinates.
   Native_Value_Lines : constant Native.Native_UInt32 := 9;

   --  What the bridge asks of a node's text, outside the router: its text,
   --  and a selection a screen reader sets, first where it starts and then
   --  where it ends (an empty one is the caret), in UTF-16 code units.
   Text_State_Selector   : constant Native.Native_UInt32 := 13;
   Select_First_Selector : constant Native.Native_UInt32 := 14;
   Select_Last_Selector  : constant Native.Native_UInt32 := 15;
   Lines_Selector        : constant Native.Native_UInt32 := 16;

   Max_Item_Copy : constant Natural := 1 + 5 * A11y.Text_Lines.Max_Lines;
   Max_UTF8_Copy : constant Natural := 65_536;
   Max_Object_Copy : constant Natural := 128;

   type UInt32_Buffer is array (Natural range 0 .. Max_Item_Copy - 1)
     of aliased Native.Native_UInt32
   with Convention => C;

   type UTF8_Buffer is array (Natural range 0 .. Max_UTF8_Copy - 1)
     of aliased Interfaces.C.char
   with Convention => C;

   type UInt64_Buffer is array (Natural range 0 .. Max_Object_Copy - 1)
     of aliased Native.Native_UInt64
   with Convention => C;

   package UInt32_Buffer_Conversions is
     new System.Address_To_Access_Conversions (UInt32_Buffer);
   package UTF8_Buffer_Conversions is
     new System.Address_To_Access_Conversions (UTF8_Buffer);
   package UInt64_Buffer_Conversions is
     new System.Address_To_Access_Conversions (UInt64_Buffer);
   package Context_Conversions is
     new System.Address_To_Access_Conversions (Callback_Context);

   --  Set by the first call any assistive technology makes into the tree;
   --  written on the thread the window system calls back on.
   Queried : Boolean := False with Atomic;

   --  Where the selection being set starts, until its end comes.
   Pending_First : Natural := 0;

   function Was_Queried return Boolean is (Queried);

   use type System.Address;
   use type Native.Native_UInt64;
   use type Native.Native_UInt32;
   use type Context_Conversions.Object_Pointer;
   use type UInt32_Buffer_Conversions.Object_Pointer;
   use type UTF8_Buffer_Conversions.Object_Pointer;
   use type UInt64_Buffer_Conversions.Object_Pointer;
   use type A11y.Results.Status_Code;
   use type Router.Routed_Reply_Kind;

   function Success return Native.Native_Status is
     (Native.Native_Status (1));

   function Failure return Native.Native_Status is
     (Native.Native_Status (0));

   function Action_Code (Action : Actions.NSAX_Action)
      return Native.Native_UInt32 is
     (case Action is
        when Actions.Press => 2,
        when Actions.Expand => 4,
        when Actions.Collapse => 5,
        when Actions.Show_Menu => 6,
        when Actions.Confirm => 15,
        when Actions.Cancel => 7,
        when Actions.Increment => 8,
        when Actions.Decrement => 9,
        when Actions.Pick => 10,
        when Actions.Raise_Item => 14,
        when Actions.Scroll_To_Visible => 13);

   function Role_Code
     (Role : A11y.MacOS_Backend.NSAccessibility_Mappings.NSAX_Role)
      return Native.Native_UInt32 is
     (Native.Native_UInt32
        (A11y.MacOS_Backend.NSAccessibility_Mappings.NSAX_Role'Pos (Role)
         + 1));

   function Context_View
     (Context : System.Address)
      return Context_Conversions.Object_Pointer
   is
   begin
      if Context = System.Null_Address then
         return null;
      end if;

      return Context_Conversions.To_Pointer (Context);
   exception
      when others =>
         return null;
   end Context_View;

   procedure Reset_Out_Parameters
     (Value_Kind  : access Native.Native_UInt32;
      Item_Count  : access Native.Native_UInt64;
      UTF8_Used   : access Native.Native_UInt64)
   is
   begin
      if Value_Kind /= null then
         Value_Kind.all := Native_Value_None;
      end if;
      if Item_Count /= null then
         Item_Count.all := 0;
      end if;
      if UTF8_Used /= null then
         UTF8_Used.all := 0;
      end if;
   end Reset_Out_Parameters;

   --  One snapshot answers for every node of the published tree: it reads
   --  the metadata of the node its Id names. Before a request is dispatched,
   --  point it at the node of the element the request came to, so a child is
   --  answered as itself and not refused as "not the root".
   procedure Retarget
     (View         : Context_Conversions.Object_Pointer;
      Session_Code : Native.Native_UInt64;
      Element_Code : Native.Native_UInt64)
   is
      Registered : A11y.MacOS_Backend.NSAccessibility_Element_Registry.Element_Record_Snapshot;
      Result     : A11y.Results.Result;
      Node       : A11y.Node_Ids.Node_Id;
   begin
      if Session_Code = 0
        or else Element_Code = 0
        or else Session_Code > Native.Native_UInt64 (Natural'Last)
        or else Element_Code > Native.Native_UInt64 (Natural'Last)
        or else not View.Snapshots.Properties.Use_Node_Metadata
      then
         return;
      end if;

      A11y.MacOS_Backend.NSAccessibility_Element_Registry.Resolve_Element
        (View.Registry.all,
         A11y.Native_Identity.From_Natural (Natural (Session_Code)),
         A11y.MacOS_Backend.NSAccessibility_Element_Registry.From_Natural (Natural (Element_Code)),
         Registered,
         Result);
      if A11y.Results.Failed (Result) then
         return;
      end if;

      Node := Registered.Element.Node;
      if A11y.Semantic_Snapshots.Has_Node (View.Snapshots.Properties.Nodes, Node) then
         View.Snapshots.Properties.Id := Node;
         View.Snapshots.Hierarchy.Node := Node;
         View.Snapshots.Action_Node := Node;
         View.Snapshots.Relation_Source := Node;
         --  What can be done to it, and its states, are the element's own.
         declare
            Metadata : constant A11y.Semantic_Snapshots.Node_Metadata :=
              A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Node);
         begin
            if Metadata.Present then
               View.Snapshots.Actions :=
                 A11y.Element_Actions.For_Element (Metadata.Role, Metadata.States, Metadata.Capabilities);
               View.Snapshots.Action_States := Metadata.States;
            end if;
         end;
      end if;
   exception
      when others =>
         null;
   end Retarget;

   --  The published node of the element Element_Code names, if it has text.
   function Text_Node
     (View         : Context_Conversions.Object_Pointer;
      Session_Code : Native.Native_UInt64;
      Element_Code : Native.Native_UInt64;
      Require_Text : Boolean := True)
      return A11y.Node_Ids.Node_Id
   is
      Registered : A11y.MacOS_Backend.NSAccessibility_Element_Registry.Element_Record_Snapshot;
      Result     : A11y.Results.Result;
   begin
      if View = null
        or else View.Registry = null
        or else View.Snapshots = null
        or else Session_Code = 0
        or else Element_Code = 0
        or else Session_Code > Native.Native_UInt64 (Natural'Last)
        or else Element_Code > Native.Native_UInt64 (Natural'Last)
        or else not View.Snapshots.Properties.Use_Node_Metadata
      then
         return A11y.Node_Ids.No_Node;
      end if;
      A11y.MacOS_Backend.NSAccessibility_Element_Registry.Resolve_Element
        (View.Registry.all,
         A11y.Native_Identity.From_Natural (Natural (Session_Code)),
         A11y.MacOS_Backend.NSAccessibility_Element_Registry.From_Natural (Natural (Element_Code)),
         Registered,
         Result);
      if A11y.Results.Failed (Result)
        or else not A11y.Semantic_Snapshots.Has_Node (View.Snapshots.Properties.Nodes, Registered.Element.Node)
        or else (Require_Text and then not A11y.Semantic_Snapshots.Metadata
          (View.Snapshots.Properties.Nodes, Registered.Element.Node).Has_Content)
      then
         return A11y.Node_Ids.No_Node;
      end if;
      return Registered.Element.Node;
   exception
      when others =>
         return A11y.Node_Ids.No_Node;
   end Text_Node;

   function Dispatch
     (Session  : Native.Native_UInt64;
      Node     : Native.Native_UInt64;
      Selector : Native.Native_UInt32;
      Operand  : Native.Native_UInt32;
      Context  : System.Address;
      Routed   : out Router.Routed_Reply)
      return Boolean
   is
      View : constant Context_Conversions.Object_Pointer :=
        Context_View (Context);
      Reply :
        A11y.MacOS_Backend.NSAccessibility_Provider_Boundary.Boundary_Reply;
   begin
      Routed := (Kind => Router.Routed_Error,
                 Status => A11y.Results.Invalid_Argument);

      if View = null
        or else View.Registry = null
        or else View.Snapshots = null
      then
         return False;
      end if;

      Retarget (View, Session, Node);
      Reply :=
        ABI.Dispatch_Callback
          (View.Registry.all,
           Session,
           Node,
           Selector,
           Operand,
           View.Snapshots.all,
           View.Last_Report);

      View.Dispatched := True;
      View.Last_Status := Reply.Status;
      Routed := Reply.Payload;

      --  A press, or the focus set, that the screen reader asked of an
      --  element is the application's to carry out: hand it over.
      if A11y.Node_Ids.Is_Valid (View.Snapshots.Properties.Id) then
         if Selector = ABI.Selector_Code (ABI.Accessibility_Perform_Action)
           and then Reply.Status = A11y.Results.Success
         then
            A11y.Native_Requests.Push
              ((A11y.Native_Requests.Activate, View.Snapshots.Properties.Id, others => <>));
         elsif Selector = ABI.Selector_Code (ABI.Accessibility_Set_Value)
           and then Operand = ABI.Attribute_Code (A11y.MacOS_Backend.NSAccessibility_Properties.Focused)
         then
            A11y.Native_Requests.Push
              ((A11y.Native_Requests.Focus, View.Snapshots.Properties.Id, others => <>));
         elsif Selector = ABI.Selector_Code (ABI.Accessibility_Set_Value)
           and then Operand = ABI.Attribute_Code (A11y.MacOS_Backend.NSAccessibility_Properties.Selected)
         then
            --  Selecting an item is what a single click does -- not an
            --  activation, which would open it.
            A11y.Native_Requests.Push
              ((A11y.Native_Requests.Select_Item, View.Snapshots.Properties.Id, others => <>));
         end if;
      end if;
      return Reply.Status = A11y.Results.Success;
   exception
      when others =>
         return False;
   end Dispatch;

   function Copy_Items
     (Items         : System.Address;
      Item_Capacity : Native.Native_UInt64;
      Item_Count    : access Native.Native_UInt64;
      Values        : UInt32_Buffer;
      Value_Count   : Natural)
      return Boolean
   is
      Buffer : constant UInt32_Buffer_Conversions.Object_Pointer :=
        UInt32_Buffer_Conversions.To_Pointer (Items);
   begin
      if Item_Count = null
        or else Items = System.Null_Address
        or else Buffer = null
        or else Value_Count > Values'Length
      then
         return False;
      end if;

      if Native.Native_UInt64 (Value_Count) > Item_Capacity then
         return False;
      end if;

      for Index in 0 .. Value_Count - 1 loop
         Buffer (Index) := Values (Index);
      end loop;
      Item_Count.all := Native.Native_UInt64 (Value_Count);
      return True;
   exception
      when others =>
         return False;
   end Copy_Items;

   function Copy_Items
     (Items         : System.Address;
      Item_Capacity : Native.Native_UInt64;
      Item_Count    : access Native.Native_UInt64;
      Values        : UInt32_Buffer)
      return Boolean
   is
      Count : Natural := 0;
   begin
      for Value of Values loop
         exit when Value = 0;
         Count := Count + 1;
      end loop;

      return Copy_Items
        (Items, Item_Capacity, Item_Count, Values, Count);
   end Copy_Items;

   function Encode_Signed_32
     (Value   : Long_Integer;
      Encoded : out Native.Native_UInt32)
      return Boolean
   is
      Min_Int32 : constant Long_Integer := -2_147_483_648;
      Max_Int32 : constant Long_Integer := 2_147_483_647;
   begin
      if Value < Min_Int32 or else Value > Max_Int32 then
         Encoded := 0;
         return False;
      end if;

      if Value < 0 then
         Encoded :=
           Native.Native_UInt32
             (4_294_967_296 + Long_Long_Integer (Value));
      else
         Encoded := Native.Native_UInt32 (Value);
      end if;
      return True;
   exception
      when others =>
         Encoded := 0;
         return False;
   end Encode_Signed_32;

   function Copy_UTF8
     (Text          : String;
      UTF8_Buffer   : System.Address;
      UTF8_Capacity : Native.Native_UInt64;
      UTF8_Used     : access Native.Native_UInt64)
      return Boolean
   is
      Buffer : constant UTF8_Buffer_Conversions.Object_Pointer :=
        UTF8_Buffer_Conversions.To_Pointer (UTF8_Buffer);
      Capacity : constant Natural :=
        Natural'Min (Natural (UTF8_Capacity), Max_UTF8_Copy);
   begin
      if UTF8_Used = null
        or else UTF8_Buffer = System.Null_Address
        or else Buffer = null
        or else Text'Length > Capacity
      then
         return False;
      end if;

      for Index in 0 .. Text'Length - 1 loop
         Buffer (Index) :=
           Interfaces.C.char'Val (Character'Pos (Text (Text'First + Index)));
      end loop;
      UTF8_Used.all := Native.Native_UInt64 (Text'Length);
      return True;
   exception
      when others =>
         return False;
   end Copy_UTF8;

   function Append_Relation_Attributes
     (Context : System.Address;
      Values  : in out UInt32_Buffer;
      Count   : in out Natural)
      return Boolean
   is
      View : constant Context_Conversions.Object_Pointer :=
        Context_View (Context);

      function Contains (Code : Native.Native_UInt32) return Boolean is
      begin
         if Count = 0 then
            return False;
         end if;

         for Index in 0 .. Count - 1 loop
            if Values (Index) = Code then
               return True;
            end if;
         end loop;
         return False;
      end Contains;
   begin
      if View = null or else View.Snapshots = null then
         return True;
      end if;

      for Relation in A11y.Relations.Relation_Kind loop
         declare
            Reply : constant Router.Routed_Reply :=
              Router.Dispatch
                ((Kind     => Router.Relation_Query,
                  Relation => Relation,
                  others   => <>),
                 View.Snapshots.all);
            Code : constant Native.Native_UInt32 :=
              ABI.Relation_Code (Relation);
         begin
            case Reply.Kind is
               when Router.Relation_Targets =>
                  if not Contains (Code) then
                     if Count = Values'Length then
                        return False;
                     end if;
                     Values (Count) := Code;
                     Count := Count + 1;
                  end if;
               when Router.Relation_Empty | Router.Relation_Not_Supported =>
                  null;
               when Router.Routed_Error =>
                  if Reply.Status = A11y.Results.Node_Unavailable then
                     null;
                  else
                     return False;
                  end if;
               when others =>
                  null;
            end case;
         end;
      end loop;

      return True;
   exception
      when others =>
         return False;
   end Append_Relation_Attributes;

   function Dispatch_Selector_Callback
     (Session  : Native.Native_UInt64;
      Node     : Native.Native_UInt64;
      Selector : Native.Native_UInt32;
      Operand  : Native.Native_UInt32;
      Context  : System.Address)
      return Native.Native_Status
   is
      Routed : Router.Routed_Reply;
   begin
      Queried := True;
      --  Match A11Y_NSAX_SELECTOR_RANGE_* in the Objective-C bridge.
      if Selector in 17 .. 22 then
         declare
            View : constant Context_Conversions.Object_Pointer := Context_View (Context);
            Target : constant A11y.Node_Ids.Node_Id := Text_Node (View, Session, Node, False);
            D : A11y.Range_Controls.Descriptor;
         begin
            if not A11y.Node_Ids.Is_Valid (Target) then
               return Failure;
            end if;
            D := A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Target).Numeric;
            if D.Id = 0 then
               return Failure;
            end if;
            case Selector is
               when 17 => return Success;
               when 18 => return Native.Native_Status (D.Current);
               when 19 => return Native.Native_Status (D.Minimum);
               when 20 => return Native.Native_Status (D.Maximum);
               when 21 => return (if D.Writable then Success else Failure);
               when others =>
                  return (if A11y.Range_Controls.Submit (D, Long_Float (Operand)) then Success else Failure);
            end case;
         end;
      end if;
      if Selector = Select_First_Selector or else Selector = Select_Last_Selector then
         declare
            View   : constant Context_Conversions.Object_Pointer := Context_View (Context);
            Target : constant A11y.Node_Ids.Node_Id := Text_Node (View, Session, Node);
         begin
            if not A11y.Node_Ids.Is_Valid (Target) or else Operand > Native.Native_UInt32 (Natural'Last) then
               return Failure;
            elsif Selector = Select_First_Selector then
               Pending_First := Natural (Operand);
               return Success;
            end if;
            declare
               Content : constant Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String :=
                 A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Target).Content;
               First   : constant Natural := A11y.UTF16_Text.From_UTF16 (Content, Pending_First);
               Last    : constant Natural := A11y.UTF16_Text.From_UTF16 (Content, Natural (Operand));
            begin
               if Last > First then
                  A11y.Native_Requests.Push ((A11y.Native_Requests.Select_Text, Target, First, Last));
               else
                  A11y.Native_Requests.Push ((A11y.Native_Requests.Set_Caret, Target, First, First));
               end if;
               return Success;
            end;
         end;
      end if;
      return
        (if Dispatch (Session, Node, Selector, Operand, Context, Routed)
         then Success
         else Failure);
   exception
      when others =>
         return Failure;
   end Dispatch_Selector_Callback;

   function Copy_Value_Callback
     (Session       : Native.Native_UInt64;
      Node          : Native.Native_UInt64;
      Selector      : Native.Native_UInt32;
      Operand       : Native.Native_UInt32;
      Value_Kind    : access Native.Native_UInt32;
      Items         : System.Address;
      Item_Capacity : Native.Native_UInt64;
      Item_Count    : access Native.Native_UInt64;
      UTF8_Buffer   : System.Address;
      UTF8_Capacity : Native.Native_UInt64;
      UTF8_Used     : access Native.Native_UInt64;
      Context       : System.Address)
      return Native.Native_Status
   is
      Routed : Router.Routed_Reply;
      Values : UInt32_Buffer := [others => 0];
      Count  : Natural := 0;
   begin
      Queried := True;
      Reset_Out_Parameters (Value_Kind, Item_Count, UTF8_Used);

      if Selector = Lines_Selector then
         declare
            View   : constant Context_Conversions.Object_Pointer := Context_View (Context);
            Target : constant A11y.Node_Ids.Node_Id := Text_Node (View, Session, Node);
         begin
            if Value_Kind = null or else not A11y.Node_Ids.Is_Valid (Target) then
               return Failure;
            end if;
            declare
               Metadata : constant A11y.Semantic_Snapshots.Node_Metadata :=
                 A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Target);
               use type A11y.Geometry.Coordinate;
               function Unsigned (Value : A11y.Geometry.Coordinate) return Native.Native_UInt32 is
                 (if Value < 0 then 0 else Native.Native_UInt32 (Value));
               Lines : Natural := 0;
            begin
               for L of Metadata.Lines loop
                  Values (1 + 5 * Lines) := Native.Native_UInt32 (A11y.UTF16_Text.To_UTF16 (Metadata.Content, L.First));
                  Values (2 + 5 * Lines) := Unsigned (L.Bounds.Origin.X);
                  Values (3 + 5 * Lines) := Unsigned (L.Bounds.Origin.Y);
                  Values (4 + 5 * Lines) := Native.Native_UInt32 (L.Bounds.Extent.Width);
                  Values (5 + 5 * Lines) := Native.Native_UInt32 (L.Bounds.Extent.Height);
                  Lines := Lines + 1;
               end loop;
               Values (0) := Native.Native_UInt32 (Lines);
               if not Copy_Items (Items, Item_Capacity, Item_Count, Values, 1 + 5 * Lines) then
                  Reset_Out_Parameters (Value_Kind, Item_Count, UTF8_Used);
                  return Failure;
               end if;
               Value_Kind.all := Native_Value_Lines;
               return Success;
            end;
         end;
      end if;

      if Selector = Text_State_Selector then
         declare
            View   : constant Context_Conversions.Object_Pointer := Context_View (Context);
            Target : constant A11y.Node_Ids.Node_Id := Text_Node (View, Session, Node);
         begin
            if Value_Kind = null or else not A11y.Node_Ids.Is_Valid (Target) then
               return Failure;
            end if;
            declare
               Metadata : constant A11y.Semantic_Snapshots.Node_Metadata :=
                 A11y.Semantic_Snapshots.Metadata (View.Snapshots.Properties.Nodes, Target);
               Room     : constant Natural :=
                 (if UTF8_Capacity < Native.Native_UInt64 (Max_UTF8_Copy) then Natural (UTF8_Capacity)
                  else Max_UTF8_Copy);
            begin
               Values (0) :=
                 (if Metadata.Caret >= 0
                  then Native.Native_UInt32 (A11y.UTF16_Text.To_UTF16 (Metadata.Content, Metadata.Caret) + 1)
                  else 0);
               Values (1) :=
                 Native.Native_UInt32 (A11y.UTF16_Text.To_UTF16 (Metadata.Content, Metadata.Selection_First));
               Values (2) :=
                 Native.Native_UInt32 (A11y.UTF16_Text.To_UTF16 (Metadata.Content, Metadata.Selection_Last));
               if not Copy_UTF8
                   (A11y.UTF16_Text.UTF8_Prefix (Metadata.Content, Room), UTF8_Buffer, UTF8_Capacity, UTF8_Used)
                 or else not Copy_Items (Items, Item_Capacity, Item_Count, Values, 3)
               then
                  Reset_Out_Parameters (Value_Kind, Item_Count, UTF8_Used);
                  return Failure;
               end if;
               Value_Kind.all := Native_Value_Text;
               return Success;
            end;
         end;
      end if;

      if Value_Kind = null
        or else not Dispatch
          (Session, Node, Selector, Operand, Context, Routed)
      then
         return Failure;
      end if;

      case Routed.Kind is
         when Router.Attribute_Set =>
            for Attribute in Properties.Core_Attribute loop
               if Routed.Attributes (Attribute) then
                  if Count = Values'Length then
                     return Failure;
                  end if;
                  Values (Count) := ABI.Attribute_Code (Attribute);
                  Count := Count + 1;
               end if;
            end loop;
            if not Append_Relation_Attributes (Context, Values, Count) then
               return Failure;
            end if;
            if not Copy_Items (Items, Item_Capacity, Item_Count, Values) then
               return Failure;
            end if;
            Value_Kind.all := Native_Value_Attribute_Array;
            return Success;

         when Router.Action_Set =>
            for Action in Actions.NSAX_Action loop
               if Routed.Actions (Action) then
                  if Count = Values'Length then
                     return Failure;
                  end if;
                  Values (Count) := Action_Code (Action);
                  Count := Count + 1;
               end if;
            end loop;
            if not Copy_Items (Items, Item_Capacity, Item_Count, Values) then
               return Failure;
            end if;
            Value_Kind.all := Native_Value_Action_Array;
            return Success;

         when Router.Attribute_String =>
            if not Copy_UTF8
              (Ada.Strings.Unbounded.To_String (Routed.Text),
               UTF8_Buffer,
               UTF8_Capacity,
               UTF8_Used)
            then
               return Failure;
            end if;
            Value_Kind.all := Native_Value_UTF8_String;
            return Success;

         when Router.Attribute_Empty_String =>
            if UTF8_Used = null then
               return Failure;
            end if;
            UTF8_Used.all := 0;
            Value_Kind.all := Native_Value_UTF8_String;
            return Success;

         when Router.Attribute_Boolean =>
            if UTF8_Used = null then
               return Failure;
            end if;
            UTF8_Used.all := (if Routed.Boolean_Item then 1 else 0);
            Value_Kind.all := Native_Value_Boolean;
            return Success;

         when Router.Attribute_Integer =>
            if UTF8_Used = null or else Routed.Integer_Item < 0 then
               return Failure;
            end if;
            UTF8_Used.all := Native.Native_UInt64 (Routed.Integer_Item);
            Value_Kind.all := Native_Value_Integer;
            return Success;

         when Router.Attribute_Role =>
            if UTF8_Used = null then
               return Failure;
            end if;
            UTF8_Used.all := Native.Native_UInt64 (Role_Code (Routed.Role));
            Value_Kind.all := Native_Value_Role;
            return Success;

         when Router.Attribute_Rectangle =>
            if not Encode_Signed_32
              (Long_Integer (Routed.Bounds.Origin.X), Values (0))
              or else not Encode_Signed_32
                (Long_Integer (Routed.Bounds.Origin.Y), Values (1))
              or else not Encode_Signed_32
                (Long_Integer (Routed.Bounds.Extent.Width), Values (2))
              or else not Encode_Signed_32
                (Long_Integer (Routed.Bounds.Extent.Height), Values (3))
              or else not Copy_Items
                (Items, Item_Capacity, Item_Count, Values, 4)
            then
               return Failure;
            end if;
            Value_Kind.all := Native_Value_Rectangle;
            return Success;

         when others =>
            return Failure;
      end case;
   exception
      when others =>
         Reset_Out_Parameters (Value_Kind, Item_Count, UTF8_Used);
         return Failure;
   end Copy_Value_Callback;

   function Copy_Object_Callback
     (Session       : Native.Native_UInt64;
      Node          : Native.Native_UInt64;
      Selector      : Native.Native_UInt32;
      Operand       : Native.Native_UInt32;
      Point_X       : Native.Native_Int64;
      Point_Y       : Native.Native_Int64;
      Items         : System.Address;
      Item_Capacity : Native.Native_UInt64;
      Item_Count    : access Native.Native_UInt64;
      Context       : System.Address)
      return Native.Native_Status
   is
      View : constant Context_Conversions.Object_Pointer :=
        Context_View (Context);
      Buffer : constant UInt64_Buffer_Conversions.Object_Pointer :=
        UInt64_Buffer_Conversions.To_Pointer (Items);
      Routed : Router.Routed_Reply;
      Backend_Session : A11y.Native_Identity.Backend_Session_Id :=
        A11y.Native_Identity.No_Session;
      Result : A11y.Results.Result;
      Count : Natural := 0;
      Is_Hit_Test : constant Boolean :=
        Selector =
          ABI.Selector_Code (ABI.Accessibility_Hit_Test);
      Is_Focused_Element : constant Boolean :=
        Selector =
          ABI.Selector_Code (ABI.Accessibility_Focused_UI_Element);

      function Add_Node
        (Target : A11y.Node_Ids.Node_Id)
         return Boolean
      is
         Element : A11y.MacOS_Backend.NSAccessibility_Element_Registry
           .Element_Id := A11y.MacOS_Backend.NSAccessibility_Element_Registry
             .No_Element;
      begin
         if not A11y.Node_Ids.Is_Valid (Target)
           or else View = null
           or else View.Registry = null
           or else View.Snapshots = null
           or else Count >= Max_Object_Copy
           or else Native.Native_UInt64 (Count + 1) > Item_Capacity
         then
            return False;
         end if;

         A11y.MacOS_Backend.NSAccessibility_Element_Registry.Ensure_Element
           (View.Registry.all,
            Backend_Session,
            View.Snapshots.Hierarchy.Root,
            Target,
            Element,
            Result);
         if A11y.Results.Failed (Result) then
            return False;
         end if;

         A11y.MacOS_Backend.NSAccessibility_Element_Registry.Bind_Main_Thread
           (View.Registry.all, Backend_Session, Element, Result);
         if A11y.Results.Failed (Result) then
            return False;
         end if;

         Buffer (Count) :=
           Native.Native_UInt64
             (A11y.MacOS_Backend.NSAccessibility_Element_Registry
                .To_Natural (Element));
         Count := Count + 1;
         return True;
      exception
         when others =>
            return False;
      end Add_Node;

      function Hit_Test_Point return A11y.Geometry.Point is
        ((X => A11y.Geometry.Coordinate (Point_X),
          Y => A11y.Geometry.Coordinate (Point_Y)));

      --  With the tree's windows known, the element at the point is the
      --  smallest of the asking element's window's own that holds it: the
      --  windows' client coordinates overlap, and the tree hangs every
      --  further window under the first.
      function Window_Hit_Test return A11y.Node_Ids.Node_Id is
         Asking : constant Natural := A11y.Node_Ids.To_Natural (View.Snapshots.Hierarchy.Node);
         Window : constant Natural :=
           (if Asking in View.Window_Of'Range then View.Window_Of (Asking) else 0);
         X : constant Long_Long_Integer := Long_Long_Integer (Point_X);
         Y : constant Long_Long_Integer := Long_Long_Integer (Point_Y);
         Best_Area : Long_Long_Integer := Long_Long_Integer'Last;
         Best : A11y.Node_Ids.Node_Id := A11y.Node_Ids.No_Node;
      begin
         if Window = 0 then
            return A11y.Node_Ids.No_Node;
         end if;
         for Index in View.Window_Of'Range loop
            --  The table is by published id (A11ykit.Stable_Ids): an id not
            --  in the tree, a gap among them, holds 0.
            if View.Window_Of (Index) = Window then
               declare
                  Box  : constant A11y.Geometry.Rectangle := View.Snapshots.Hierarchy.Bounds (Index);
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
                     Best := A11y.Node_Ids.From_Natural (Index);
                  end if;
               end;
            end if;
         end loop;
         return Best;
      end Window_Hit_Test;

      function Add_Hit_Test_Node return Boolean is
         Reply : constant
           A11y.MacOS_Backend.NSAccessibility_Hierarchy.Node_Reply :=
             A11y.MacOS_Backend.NSAccessibility_Hierarchy.Hit_Test
               (View.Snapshots.Hierarchy,
                Hit_Test_Point,
                View.Snapshots.Limits);
      begin
         if View.Window_Of (View.Window_Of'First) /= 0 then
            declare
               Hit : constant A11y.Node_Ids.Node_Id := Window_Hit_Test;
            begin
               return (if A11y.Node_Ids.Is_Valid (Hit) then Add_Node (Hit) else True);
            end;
         end if;
         if Reply.Found then
            return Add_Node (Reply.Node);
         elsif Reply.Status = A11y.Results.Success then
            return True;
         end if;

         return False;
      exception
         when others =>
            return False;
      end Add_Hit_Test_Node;

      function Add_Focused_Node return Boolean is
         Reply : constant
           A11y.MacOS_Backend.NSAccessibility_Hierarchy.Node_Reply :=
             A11y.MacOS_Backend.NSAccessibility_Hierarchy.Focused
               (View.Snapshots.Hierarchy,
                View.Snapshots.Limits);
      begin
         if Reply.Found then
            return Add_Node (Reply.Node);
         elsif Reply.Status = A11y.Results.Success then
            return True;
         end if;

         return False;
      exception
         when others =>
            return False;
      end Add_Focused_Node;

   begin
      Queried := True;
      if Item_Count /= null then
         Item_Count.all := 0;
      end if;

      if Item_Count = null
        or else Items = System.Null_Address
        or else Buffer = null
        or else View = null
        or else View.Registry = null
        or else View.Snapshots = null
        or else Item_Capacity = 0
        or else Session = 0
      then
         return Failure;
      end if;

      Backend_Session := A11y.Native_Identity.From_Natural
        (Natural (Session));
      if not A11y.Native_Identity.Is_Valid (Backend_Session) then
         return Failure;
      end if;

      if not Dispatch (Session, Node, Selector, Operand, Context, Routed) then
         return Failure;
      end if;

      case Routed.Kind is
         when Router.Hierarchy_Node =>
            if not Add_Node (Routed.Node) then
               return Failure;
            end if;
         when Router.Hierarchy_Children =>
            declare
               Children : constant A11y.Trees.Child_Vectors.Vector :=
                 Routed.Children;
            begin
               for Child of Children loop
                  --  Another window's own node hangs under the first window
                  --  in the tree; it is shown in its own window, not here.
                  if A11y.Node_Ids.To_Natural (Child) in View.Window_Of'Range
                    and then View.Window_Of (A11y.Node_Ids.To_Natural (Child)) = A11y.Node_Ids.To_Natural (Child)
                  then
                     null;
                  elsif not Add_Node (Child) then
                     return Failure;
                  end if;
               end loop;
            end;
         when Router.Hierarchy_Empty =>
            null;
         when Router.Element_Id =>
            if Is_Hit_Test then
               if not Add_Hit_Test_Node then
                  return Failure;
               end if;
            elsif Is_Focused_Element then
               if not Add_Focused_Node then
                  return Failure;
               end if;
            elsif not Add_Node (View.Snapshots.Hierarchy.Node) then
               return Failure;
            end if;
         when Router.Relation_Targets =>
            declare
               Targets : constant A11y.Relations.Target_Vectors.Vector :=
                 Routed.Relation_Target_Nodes;
            begin
               for Target of Targets loop
                  if not Add_Node (Target) then
                     return Failure;
                  end if;
               end loop;
            end;
         when Router.Relation_Empty =>
            null;
         when others =>
            return Failure;
      end case;

      Item_Count.all := Native.Native_UInt64 (Count);
      return Success;
   exception
      when others =>
         if Item_Count /= null then
            Item_Count.all := 0;
         end if;
         return Failure;
   end Copy_Object_Callback;

end A11y.MacOS_Backend.NSAccessibility_Native_Callbacks;
