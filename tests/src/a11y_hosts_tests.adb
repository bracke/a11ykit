with Ada.Strings.Unbounded;

with A11y.Geometry;
with A11y.Hosts;
with A11y.Results;
with A11y.Roles;
with A11y.States;

with A11ykit_Test_Support;

package body A11y_Hosts_Tests is
   use Ada.Strings.Unbounded;
   use type A11y.Results.Status_Code;
   use type A11y.Roles.Role;

   procedure Check (Condition : Boolean; Message : String)
      renames A11ykit_Test_Support.Check;

   function Box (X, Y, Width, Height : Natural) return A11y.Geometry.Rectangle is
     ((Origin => (X => A11y.Geometry.Coordinate (X), Y => A11y.Geometry.Coordinate (Y)),
       Extent => (Width => A11y.Geometry.Length (Width), Height => A11y.Geometry.Length (Height))));

   function Item
     (Role   : A11y.Roles.Role;
      Bounds : A11y.Geometry.Rectangle;
      Name   : String;
      States : A11y.States.State_Set := A11y.States.Empty_State_Set)
      return A11y.Hosts.Node is
     ((Role        => Role,
       Bounds      => Bounds,
       Name        => To_Unbounded_String (Name),
       Description => Null_Unbounded_String,
       States      => A11y.States.With_State (States, A11y.States.Enabled),
       Parent      => 0,
       others      => <>));

   --  A window holding a menu bar with a menu item, a check box and a
   --  focused search field; the check box comes before the bar it sits in.
   function Flat return A11y.Hosts.Node_Vectors.Vector is
      Result : A11y.Hosts.Node_Vectors.Vector;
   begin
      Result.Append (Item (A11y.Roles.Window, Box (0, 0, 200, 100), "window"));
      Result.Append
        (Item (A11y.Roles.Check_Box, Box (100, 0, 20, 20), "wrap",
               A11y.States.With_State (A11y.States.Empty_State_Set, A11y.States.Checked)));
      Result.Append (Item (A11y.Roles.Menu_Bar, Box (0, 0, 200, 20), "menu bar"));
      Result.Append (Item (A11y.Roles.Menu_Item, Box (0, 0, 40, 20), "file"));
      Result.Append
        (Item (A11y.Roles.Search_Field, Box (0, 20, 200, 20), "search",
               A11y.States.With_State (A11y.States.Empty_State_Set, A11y.States.Focused)));
      return Result;
   end Flat;

   procedure Run is
      Tree : constant A11y.Hosts.Tree := A11y.Hosts.Nested (Flat);
   begin
      Check (Natural (Tree.Nodes.Length) = 5, "nesting keeps every node, in order");
      Check (Tree.Nodes (1).Parent = 0, "the window encloses everything and is the root");
      Check (Tree.Nodes (2).Parent = 3, "a node drawn before its container is nested in it");
      Check (Tree.Nodes (3).Parent = 1, "the menu bar sits in the window");
      Check (Tree.Nodes (4).Parent = 3, "the menu item sits in the menu bar");
      Check (Tree.Nodes (5).Parent = 1, "the search field sits in the window");
      Check (Tree.Focused = 5, "the focused node is the tree's focus");
      Check (Tree.Nodes (2).Role = A11y.Roles.Check_Box and then Tree.Nodes (2).States (A11y.States.Checked),
             "nesting keeps roles and states as given");
      Check (A11y.Hosts.Nested (A11y.Hosts.Node_Vectors.Empty_Vector).Nodes.Is_Empty,
             "no nodes nest to an empty tree");

      A11y.Hosts.Start;
      declare
         use A11y.Hosts;
         Rows : Node_Vectors.Vector;
         Outline : A11y.Hosts.Tree;
      begin
         Rows.Append (Item (A11y.Roles.Window, Box (0, 0, 300, 240), "window"));
         Rows.Append (Item (A11y.Roles.List, Box (0, 0, 200, 200), "folders"));
         Rows (2).Value := Tree_Value;
         for I in 1 .. 4 loop
            Rows.Append (Item (A11y.Roles.List_Item, Box (0, I * 24, 200, 24), "row"));
         end loop;
         Rows (3).Value := Tree_Row_Value (1, Expanded);
         Rows (4).Value := Tree_Row_Value (2, Leaf);
         Rows (5).Value := Tree_Row_Value (1, Collapsed);
         Rows (6).Value := To_Unbounded_String ("a11y:row:LEAF 999");
         Outline := Nested (Rows);
         Check (Outline.Nodes (2).Role = A11y.Roles.Tree and Outline.Nodes (3).Role = A11y.Roles.Tree_Item
                and Outline.Nodes (3).States (A11y.States.Expanded), "tree roles and expansion");
         Check (Outline.Nodes (4).Parent = 3 and Outline.Nodes (5).Parent = 2
                and Outline.Nodes (5).States (A11y.States.Expandable)
                and not Outline.Nodes (5).States (A11y.States.Expanded), "visible parent and sibling");
         Check (Outline.Nodes (6).Role = A11y.Roles.List_Item, "invalid tree value stays ordinary");
         Publish (Outline);
         Check (Last_Publish_Status = A11y.Results.Success, "native tree publication");
      end;
      A11y.Hosts.Publish (Tree);
      Check (A11y.Hosts.Last_Publish_Status = A11y.Results.Success,
             "a tree in A11y roles reaches the host provider or its validating fallback");
      Check (A11y.Hosts.Last_Published_Event_Count > 0, "publication delivers semantic events");
      Check (A11y.Hosts.Last_Publish_Backend_Name'Length > 0, "publication names the backend that took it");
      declare
         Empty : A11y.Hosts.Tree;
      begin
         A11y.Hosts.Publish (Empty);
         Check (A11y.Hosts.Last_Publish_Status /= A11y.Results.Success, "an empty tree is refused");
      end;
      declare
         Request : A11y.Hosts.Request;
         Waiting : constant Boolean := A11y.Hosts.Next_Request (Request);
      begin
         Check (not Waiting and then Request.Node = 0, "no request waits where no screen reader asked");
      end;
      A11y.Hosts.Stop;
      A11y.Hosts.Stop;
   end Run;

end A11y_Hosts_Tests;
