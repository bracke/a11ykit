with A11ykit;
with A11y.Range_Controls;
with A11ykit.Provider;
with A11ykit.Tree;

package body A11y.Hosts is

   use type A11y.Geometry.Coordinate;

   --  The host providers carry the compatibility roles; each A11y role goes
   --  out as the nearest of them.
   function Carried_Role (Role : A11y.Roles.Role) return A11ykit.Role is
     (case Role is
         when A11y.Roles.Application => A11ykit.Role_Application,
         when A11y.Roles.Window => A11ykit.Role_Window,
         when A11y.Roles.Dialog | A11y.Roles.Alert => A11ykit.Role_Dialog,
         when A11y.Roles.Tool_Bar | A11y.Roles.Menu_Bar => A11ykit.Role_Toolbar,
         when A11y.Roles.Button | A11y.Roles.Toggle_Button | A11y.Roles.Check_Box | A11y.Roles.Radio_Button
            | A11y.Roles.Combo_Box | A11y.Roles.Menu_Item | A11y.Roles.Link | A11y.Roles.Column
            | A11y.Roles.Spin_Button | A11y.Roles.Slider => A11ykit.Role_Button,
         when A11y.Roles.Text_Field | A11y.Roles.Search_Field | A11y.Roles.Password_Field => A11ykit.Role_Text_Input,
         when A11y.Roles.List | A11y.Roles.Tree | A11y.Roles.Tab_List => A11ykit.Role_List,
         when A11y.Roles.List_Item | A11y.Roles.Tree_Item | A11y.Roles.Tab => A11ykit.Role_List_Item,
         when A11y.Roles.Table => A11ykit.Role_Table,
         when A11y.Roles.Row => A11ykit.Role_Table_Row,
         when A11y.Roles.Heading => A11ykit.Role_Heading,
         when A11y.Roles.Status | A11y.Roles.Progress_Bar => A11ykit.Role_Status,
         when A11y.Roles.Custom => A11ykit.Role_Unknown,
         when A11y.Roles.Group | A11y.Roles.Region | A11y.Roles.Cell | A11y.Roles.Menu | A11y.Roles.Text
            | A11y.Roles.Static_Text | A11y.Roles.Scroll_Bar | A11y.Roles.Image | A11y.Roles.Separator
            | A11y.Roles.Tooltip | A11y.Roles.Document | A11y.Roles.Canvas => A11ykit.Role_Pane);

   --  A rectangle in the providers' framebuffer pixels: negative edges are
   --  clipped to the origin.
   function Carried_Bounds (Box : A11y.Geometry.Rectangle) return A11ykit.Rectangle is
      Left   : constant A11y.Geometry.Coordinate := A11y.Geometry.Coordinate'Max (Box.Origin.X, 0);
      Top    : constant A11y.Geometry.Coordinate := A11y.Geometry.Coordinate'Max (Box.Origin.Y, 0);
      Right  : constant A11y.Geometry.Coordinate :=
        A11y.Geometry.Coordinate'Max (A11y.Geometry.Right (Box), Left);
      Bottom : constant A11y.Geometry.Coordinate :=
        A11y.Geometry.Coordinate'Max (A11y.Geometry.Bottom (Box), Top);
      Limit  : constant A11y.Geometry.Coordinate := A11y.Geometry.Coordinate (Natural'Last);
   begin
      return
        (X      => Natural (A11y.Geometry.Coordinate'Min (Left, Limit)),
         Y      => Natural (A11y.Geometry.Coordinate'Min (Top, Limit)),
         Width  => Natural (A11y.Geometry.Coordinate'Min (Right - Left, Limit)),
         Height => Natural (A11y.Geometry.Coordinate'Min (Bottom - Top, Limit)));
   end Carried_Bounds;

   function Semantic_Bounds (Box : A11ykit.Rectangle) return A11y.Geometry.Rectangle is
     ((Origin => (X => A11y.Geometry.Coordinate (Box.X), Y => A11y.Geometry.Coordinate (Box.Y)),
       Extent => (Width => A11y.Geometry.Length (Box.Width), Height => A11y.Geometry.Length (Box.Height))));

   --  The carried states: Selected stands for selected, pressed and checked
   --  alike (the providers announce a selected button as pressed).
   function Carried_State (States : A11y.States.State_Set) return A11ykit.State is
     ((Enabled  => States (A11y.States.Enabled) or else States (A11y.States.Sensitive),
       Selected =>
         States (A11y.States.Selected) or else States (A11y.States.Pressed) or else States (A11y.States.Checked),
       Focused  => States (A11y.States.Focused),
       Active   => States (A11y.States.Active)));

   function Carried_Node (Item : Node; Parent : Natural) return A11ykit.Tree.Node is
     ((Node_Role   => Carried_Role (Item.Role),
       Bounds      => Carried_Bounds (Item.Bounds),
       Name        => Item.Name,
       Description => Item.Description,
       Node_State  => Carried_State (Item.States),
       Parent      => Parent));

   function Carried_Detail (Item : Node) return A11ykit.Tree.Detail is
     ((Has_Exact_Role => True,
       Expandable => Item.States (A11y.States.Expandable),
       Expanded   => Item.States (A11y.States.Expanded),
       Exact_Role  => Item.Role,
       Has_Content => Item.Has_Content,
       Content     => Item.Content,
       Caret       => Item.Caret,
       Selection_First => Item.Selection_First,
       Selection_Last  => Item.Selection_Last,
       Level       => Item.Level,
       Value       => Item.Value,
       Lines       => Item.Lines));

   function Tree_Value return UString is
     (Ada.Strings.Unbounded.To_Unbounded_String ("a11y:tree:1"));

   function Tree_Row_Value (Depth : Tree_Depth; State : Branch_State) return UString is
     (Ada.Strings.Unbounded.To_Unbounded_String ("a11y:row:" & State'Image & Depth'Image));

   procedure Resolve_Trees (Result : in out Tree) is
      use Ada.Strings.Unbounded;
      use type A11y.Roles.Role;
      Parents : array (Tree_Depth) of Natural := [others => 0];
      Root, Last : Natural := 0;
   begin
      for I in 1 .. Result.Nodes.Last_Index loop
         declare
            Row : Node renames Result.Nodes (I);
         begin
            if Row.Role = A11y.Roles.List and then Row.Value = Tree_Value then
               Row.Role := A11y.Roles.Tree;
               Row.Value := Null_Unbounded_String;
               Root := I;
               Last := 0;
               Parents := [others => 0];
            elsif Root /= 0 and then Row.Role = A11y.Roles.List_Item and then Row.Parent = Root
              and then Length (Row.Value) in 15 .. 22
            then
               declare
                  Value : constant String := To_String (Row.Value);
                  Space : constant Natural := Ada.Strings.Unbounded.Index (Row.Value, " ");
               begin
                  if Value (1 .. 9) = "a11y:row:" and then Space > 10 then
                     declare
                        Level : constant Tree_Depth := Tree_Depth'Value (Value (Space .. Value'Last));
                        State : constant Branch_State := Branch_State'Value (Value (10 .. Space - 1));
                     begin
                        if Row.Value = Tree_Row_Value (Level, State) then
                           while Last >= Level loop
                              Parents (Last) := 0;
                              Last := Last - 1;
                           end loop;
                           if Level > 1 and then Parents (Level - 1) > 0 then
                              Row.Parent := Parents (Level - 1);
                           end if;
                           Row.Role := A11y.Roles.Tree_Item;
                           Row.States (A11y.States.Expandable) := State /= Leaf;
                           Row.States (A11y.States.Expanded) := State = Expanded;
                           Row.Value := Null_Unbounded_String;
                           Parents (Level) := (if State = Expanded then I else 0);
                           Last := Level;
                        end if;
                     end;
                  end if;
               exception
                  when Constraint_Error => null; -- Ordinary or malformed value, leave the row unchanged.
               end;
            end if;
         end;
      end loop;
   end Resolve_Trees;

   function Nested (Flat : Node_Vectors.Vector) return Tree is
      Carried : A11ykit.Tree.Node_Vectors.Vector;
      Built   : A11ykit.Tree.Accessibility_Tree;
      Result  : Tree;
   begin
      for Item of Flat loop
         Carried.Append (Carried_Node (Item, 0));
      end loop;
      Built := A11ykit.Tree.Build (Carried);
      Result.Nodes := Flat;
      for Index in Result.Nodes.First_Index .. Result.Nodes.Last_Index loop
         Result.Nodes (Index).Parent := Built.Nodes (Index).Parent;
      end loop;
      Result.Focused := Built.Focused;
      Resolve_Trees (Result);
      return Result;
   end Nested;

   function Available return Boolean renames A11ykit.Provider.Available;

   function Listening return Boolean renames A11ykit.Provider.Listening;

   procedure Start renames A11ykit.Provider.Start;

   procedure Stop is
   begin
      A11ykit.Provider.Stop;
      A11y.Range_Controls.Clear;
   end Stop;

   procedure Publish (Item : Tree) is
      Carried : A11ykit.Tree.Accessibility_Tree;
   begin
      for Each of Item.Nodes loop
         Carried.Nodes.Append (Carried_Node (Each, Each.Parent));
         Carried.Details.Append (Carried_Detail (Each));
      end loop;
      Carried.Focused := Item.Focused;
      A11ykit.Provider.Publish (Carried);
   end Publish;

   procedure Attach_Window (Window : System.Address; Top_Level : Positive := 1) is
   begin
      A11ykit.Provider.Attach_Window (Window, Top_Level);
   end Attach_Window;

   procedure Service renames A11ykit.Provider.Service;

   procedure Set_Active (Active : Boolean) renames A11ykit.Provider.Set_Active;

   --  The provider's requests, sorted as they are taken: each kind waits in
   --  its own queue for the function that answers it. Bounded, as a screen
   --  reader that floods them loses the oldest.
   Queue_Limit : constant := 256;
   package Request_Queues is new Ada.Containers.Vectors (Positive, Request);
   package Text_Queues is new Ada.Containers.Vectors (Positive, Text_Request);
   Plain_Waiting : Request_Queues.Vector;
   Text_Waiting  : Text_Queues.Vector;

   procedure Take_From_Provider is
      Carried : A11ykit.Provider.Request;
   begin
      while A11ykit.Provider.Next_Request (Carried) loop
         case Carried.Kind is
            when A11ykit.Provider.Activate_Request | A11ykit.Provider.Focus_Request
               | A11ykit.Provider.Select_Request =>
               if Natural (Plain_Waiting.Length) = Queue_Limit then
                  Plain_Waiting.Delete_First;
               end if;
               Plain_Waiting.Append
                 (Request'
                    (Kind   =>
                       (case Carried.Kind is
                           when A11ykit.Provider.Focus_Request  => Focus_Request,
                           when A11ykit.Provider.Select_Request => Select_Request,
                           when others                          => Activate_Request),
                     Node   => Carried.Node,
                     Bounds => Semantic_Bounds (Carried.Bounds)));
            when A11ykit.Provider.Set_Caret_Request | A11ykit.Provider.Select_Text_Request =>
               if Natural (Text_Waiting.Length) = Queue_Limit then
                  Text_Waiting.Delete_First;
               end if;
               Text_Waiting.Append
                 (Text_Request'
                    (Kind  => (if A11ykit.Provider."=" (Carried.Kind, A11ykit.Provider.Set_Caret_Request)
                               then Set_Caret_Request else Select_Text_Request),
                     Node  => Carried.Node,
                     First => Carried.First,
                     Last  => Carried.Last));
         end case;
      end loop;
   end Take_From_Provider;

   function Next_Request (Item : out Request) return Boolean is
   begin
      Take_From_Provider;
      if not Plain_Waiting.Is_Empty then
         Item := Plain_Waiting.First_Element;
         Plain_Waiting.Delete_First;
         return True;
      end if;
      Item := (others => <>);
      return False;
   end Next_Request;

   function Next_Text_Request (Item : out Text_Request) return Boolean is
   begin
      Take_From_Provider;
      if not Text_Waiting.Is_Empty then
         Item := Text_Waiting.First_Element;
         Text_Waiting.Delete_First;
         return True;
      end if;
      Item := (others => <>);
      return False;
   end Next_Text_Request;

   procedure Announce (Message : String; Level : Urgency := Polite) is
   begin
      A11ykit.Provider.Announce
        (Message, (case Level is
                      when Polite    => A11ykit.Provider.Polite,
                      when Assertive => A11ykit.Provider.Assertive));
   end Announce;

   function Last_Publish_Status return A11y.Results.Status_Code renames A11ykit.Provider.Last_Publish_Status;

   function Last_Published_Event_Count return Natural renames A11ykit.Provider.Last_Published_Event_Count;

   function Last_Publish_Backend_Name return String renames A11ykit.Provider.Last_Publish_Backend_Name;

   function Backend_Name return String renames A11ykit.Provider.Backend_Name;

end A11y.Hosts;
