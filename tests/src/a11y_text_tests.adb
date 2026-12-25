with Ada.Strings.Unbounded;
with Ada.Strings.Wide_Wide_Unbounded;

with A11y.Capabilities;
with A11y.Geometry;
with A11y.Hosts;
with A11y.Linux.ATSPi_DBus_Boundary;
with A11y.Linux.ATSPi_Method_Router;
with A11y.Linux.ATSPi_Node_Text;
with A11y.Linux.ATSPi_Objects;
with A11y.Linux.ATSPi_Requests;
with A11y.Linux.DBus_Messages;
with A11y.Native_Identity;
with A11y.Node_Ids;
with A11y.Nodes;
with A11y.Properties;
with A11y.Results;
with A11y.Roles;
with A11y.Semantic_Snapshots;
with A11y.States;
with A11y.Text_Lines;
with A11y.UTF16_Text;

with A11ykit;
with A11ykit.Compatibility;
with A11ykit.Tree;

with A11ykit_Test_Support;

package body A11y_Text_Tests is
   use Ada.Strings.Unbounded;
   use type A11y.Geometry.Coordinate;
   use type A11y.Geometry.Length;
   use type A11y.Geometry.Rectangle;
   use type A11y.Linux.ATSPi_DBus_Boundary.DBus_Reply_Kind;
   use type A11y.Linux.ATSPi_Method_Router.Routed_Reply_Kind;
   use type A11y.Properties.Property_Status;
   use type A11y.Linux.ATSPi_Node_Text.Move_Kind;
   use type A11y.Linux.ATSPi_Node_Text.Reply_Kind;
   use type A11y.Linux.ATSPi_Requests.Request_Kind;
   use type A11y.Node_Ids.Node_Id;
   use type A11y.Results.Status_Code;
   use type A11y.Roles.Role;

   procedure Check (Condition : Boolean; Message : String)
      renames A11ykit_Test_Support.Check;

   Sample : constant Wide_Wide_String := "One fine day. He left!  Then" & Wide_Wide_Character'Val (10) & "more";

   function Run_Of (Offset, Granularity : Natural) return String is
      First, Last : Natural;
   begin
      A11y.Linux.ATSPi_Node_Text.Run_At (Sample, Offset, Granularity, First, Last);
      return First'Image & Last'Image;
   end Run_Of;

   function Meta return A11y.Semantic_Snapshots.Node_Metadata is
     ((Present         => True,
       Has_Content     => True,
       Content         => Ada.Strings.Wide_Wide_Unbounded.To_Unbounded_Wide_Wide_String ("Hello world. Bye"),
       Caret           => 3,
       Selection_First => 6,
       Selection_Last  => 11,
       Bounds          => (Status => A11y.Properties.Present,
                           Value  => (Origin => (X => 5, Y => 7), Extent => (Width => 40, Height => 9))),
       others          => <>));

   procedure Test_Runs is
   begin
      Check (Run_Of (5, 0) = " 5 6", "a character run is one character");
      Check (Run_Of (5, 1) = " 4 9", "a word runs on through the blank after it");
      Check (Run_Of (3, 1) = " 0 4", "a blank belongs to the word before it");
      Check (Run_Of (0, 2) = " 0 14", "a sentence ends after its terminator and blanks");
      Check (Run_Of (17, 2) = " 14 24", "a sentence after another starts at its first letter");
      Check (Run_Of (26, 2) = " 24 29", "a sentence without a terminator runs to a line end");
      Check (Run_Of (10, 3) = " 0 29", "a line runs through its line feed");
      Check (Run_Of (30, 3) = " 29 33", "the last line runs to the end");
      Check (Run_Of (33, 1) = " 29 33", "past the end is the last unit");
      Check (Run_Of (12, 4) = " 0 33", "a paragraph is the whole text");
      declare
         First, Last : Natural;
      begin
         A11y.Linux.ATSPi_Node_Text.Run_At ("", 0, 1, First, Last);
         Check (First = 0 and then Last = 0, "an empty text has an empty run");
         A11y.Linux.ATSPi_Node_Text.Run_At ("She said ""Go."" Then", 15, 2, First, Last);
         Check (First = 15, "a sentence may close with a quote" & First'Image);
      end;
   end Test_Runs;

   procedure Test_Methods is
      Asked : A11y.Linux.ATSPi_Node_Text.Move;
      Reply : A11y.Linux.ATSPi_Node_Text.Reply;

      function Ask (Method : String; A, B, C : Integer := 0) return A11y.Linux.ATSPi_Node_Text.Reply is
        (A11y.Linux.ATSPi_Node_Text.Handle (Method, A, B, C, Meta, Asked));
   begin
      Reply := Ask ("GetText", 0, -1);
      Check (Reply.Kind = A11y.Linux.ATSPi_Node_Text.String_Reply and then Reply.Text = "Hello world. Bye",
             "GetText to -1 reads to the end");
      Check (Ask ("GetText", 6, 11).Text = "world", "GetText reads a run");
      Check (Ask ("GetText", 9, 4).Text = "", "GetText of a reversed run is empty");
      Check (Ask ("GetText", -3, 200).Text = "Hello world. Bye", "GetText clamps its offsets");
      Check (Ask ("GetCharacterCount").First = 16, "the character count");
      Check (Ask ("GetCaretOffset").First = 3, "the caret");
      Check (Ask ("GetCharacterAtOffset", 1).First = Character'Pos ('e'), "a character at an offset");
      Check (Ask ("GetCharacterAtOffset", 16).First = 0, "no character past the end");
      Reply := Ask ("GetStringAtOffset", 7, 1);
      Check (Reply.Kind = A11y.Linux.ATSPi_Node_Text.Range_Reply and then Reply.Text = "world. "
             and then Reply.First = 6 and then Reply.Last = 13, "GetStringAtOffset by word");
      Check (Ask ("GetStringAtOffset", 20, 1).Text = "", "GetStringAtOffset past the end is empty");
      Check (Ask ("GetTextAtOffset", 1, 3).Text = "Hello world. ", "GetTextAtOffset by sentence");
      Check (Ask ("GetTextBeforeOffset", 14, 1).Text = "world. ", "the word before");
      Check (Ask ("GetTextBeforeOffset", 2, 1).Text = "", "no word before the first");
      Check (Ask ("GetTextAfterOffset", 1, 1).Text = "world. ", "the word after");
      Check (Ask ("GetTextAfterOffset", 14, 1).Text = "", "no word after the last");
      Check (Ask ("GetTextAtOffset", 1, 5).Text = "Hello world. Bye", "a line");
      Check (Ask ("GetTextAtOffset", 1, 0).Text = "e", "a character by boundary");
      Check (Ask ("GetTextAtOffset", -1, 1).Text = "", "no text at a negative offset");
      Check (Ask ("GetNSelections").First = 1, "one selection");
      Reply := Ask ("GetSelection", 0);
      Check (Reply.Kind = A11y.Linux.ATSPi_Node_Text.Pair_Reply and then Reply.First = 6 and then Reply.Last = 11,
             "the selection");
      Check (Ask ("GetSelection", 1).Last = 0, "no second selection");

      Reply := Ask ("SetCaretOffset", 8);
      Check (Reply.Flag and then Asked.Kind = A11y.Linux.ATSPi_Node_Text.Move_Caret and then Asked.First = 8,
             "setting the caret asks the application to move it");
      Reply := Ask ("SetCaretOffset", 17);
      Check (not Reply.Flag and then Asked.Kind = A11y.Linux.ATSPi_Node_Text.No_Move,
             "a caret past the end is refused");
      Reply := Ask ("SetSelection", 0, 9, 2);
      Check (Reply.Flag and then Asked.Kind = A11y.Linux.ATSPi_Node_Text.Move_Selection
             and then Asked.First = 2 and then Asked.Last = 9, "setting a selection orders its ends");
      Reply := Ask ("SetSelection", 1, 2, 9);
      Check (not Reply.Flag, "only the first selection is set");
      Reply := Ask ("AddSelection", 0, 40);
      Check (Reply.Flag and then Asked.First = 0 and then Asked.Last = 16, "adding a selection clamps it");
      Reply := Ask ("AddSelection", -1, 4);
      Check (not Reply.Flag, "a negative offset selects nothing");
      Reply := Ask ("RemoveSelection", 0);
      Check (Reply.Flag and then Asked.Kind = A11y.Linux.ATSPi_Node_Text.Move_Selection
             and then Asked.Last = 0, "removing the selection asks to clear it");
      Check (not Ask ("RemoveSelection", 1).Flag, "there is no second selection to remove");
      Reply := Ask ("GetRangeExtents", 0, 3, 0);
      Check (Reply.Kind = A11y.Linux.ATSPi_Node_Text.Extents_Reply and then Reply.Bounds.Origin.X = 5
             and then Reply.Bounds.Extent.Width = 40, "a run's extents are the node's");
      Check (Ask ("GetOffsetAtPoint", 1, 1, 0).First = -1, "no offset is found at a point");
      Check (Ask ("GetAttributeRun", 0, 0).Kind = A11y.Linux.ATSPi_Node_Text.Unsupported,
             "other methods are not answered here");
   end Test_Methods;

   procedure Test_Snapshot is
      Tree     : A11ykit.Tree.Accessibility_Tree;
      Result   : A11y.Results.Result;
      Snapshot : A11y.Semantic_Snapshots.Semantic_Snapshot;
   begin
      Tree.Nodes.Append
        (A11ykit.Tree.Node'(Node_Role => A11ykit.Role_Window, Bounds => (0, 0, 100, 100),
                            Name => To_Unbounded_String ("Book"),
          Description => Null_Unbounded_String, Node_State => (Enabled => True, others => False), Parent => 0));
      Tree.Nodes.Append
        (A11ykit.Tree.Node'(Node_Role => A11ykit.Role_Heading, Bounds => (0, 0, 100, 10),
                            Name => To_Unbounded_String ("One"),
          Description => Null_Unbounded_String, Node_State => (Enabled => True, others => False), Parent => 1));
      Tree.Nodes.Append
        (A11ykit.Tree.Node'(Node_Role => A11ykit.Role_Button, Bounds => (0, 20, 30, 10),
                            Name => To_Unbounded_String ("Next"),
          Description => Null_Unbounded_String, Node_State => (Enabled => True, others => False), Parent => 1));
      Tree.Details.Append (A11ykit.Tree.Detail'(others => <>));
      Tree.Details.Append
        (A11ykit.Tree.Detail'(Has_Content => True, Content => To_Unbounded_String ("One " & Character'Val (16#C3#)
                                                               & Character'Val (16#A9#)),
          Caret => 9, Level => 2, others => <>));
      Tree.Details.Append
        (A11ykit.Tree.Detail'(Has_Exact_Role => True, Exact_Role => A11y.Roles.Link,
                              Value => To_Unbounded_String ("p. 2"),
          others => <>));
      Snapshot := A11ykit.Compatibility.To_Semantic_Snapshot (Tree, Result);
      Check (A11y.Results.Succeeded (Result), "a tree with details converts");
      declare
         Heading : constant A11y.Semantic_Snapshots.Node_Metadata :=
           A11y.Semantic_Snapshots.Metadata (Snapshot, A11ykit.Compatibility.Node_Id_For_Index (Tree, 2));
         Link    : constant A11y.Semantic_Snapshots.Node_Metadata :=
           A11y.Semantic_Snapshots.Metadata (Snapshot, A11ykit.Compatibility.Node_Id_For_Index (Tree, 3));
         Window  : constant A11y.Semantic_Snapshots.Node_Metadata :=
           A11y.Semantic_Snapshots.Metadata (Snapshot, A11ykit.Compatibility.Node_Id_For_Index (Tree, 1));
      begin
         Check (Heading.Has_Content
                and then Ada.Strings.Wide_Wide_Unbounded.Length (Heading.Content) = 5,
                "a node's content is decoded from UTF-8");
         Check (Heading.Caret = 5, "a caret past the text is clamped to its end");
         Check (Heading.Heading_Level = 2, "a heading carries its level");
         Check (Heading.Capabilities (A11y.Capabilities.Text), "a node with content offers text");
         Check (Link.Role = A11y.Roles.Link, "an exact role is reported");
         Check (Link.Capabilities (A11y.Capabilities.Action), "an exact role keeps what the node does");
         Check (Link.Value_Text.Status = A11y.Properties.Present
                and then Link.Value_Text.Value = "p. 2", "a value is carried");
         Check (not Link.Has_Content and then not Window.Capabilities (A11y.Capabilities.Text),
                "a node without content offers no text");
         Check (Window.Role = A11y.Roles.Window and then Window.Heading_Level = 0,
                "a node without details is as before");
      end;

      --  Lines are carried where they fit the text, and left out where not.
      declare
         Two : A11y.Text_Lines.Line_Vectors.Vector;
      begin
         Two.Append (A11y.Text_Lines.Line'(0, (Origin => (X => 0, Y => 0), Extent => (Width => 10, Height => 5))));
         Two.Append (A11y.Text_Lines.Line'(4, (Origin => (X => 0, Y => 5), Extent => (Width => 10, Height => 5))));
         Tree.Details (2).Lines := Two;
         Snapshot := A11ykit.Compatibility.To_Semantic_Snapshot (Tree, Result);
         Check (A11y.Results.Succeeded (Result)
                and then Natural (A11y.Semantic_Snapshots.Metadata
                  (Snapshot, A11ykit.Compatibility.Node_Id_For_Index (Tree, 2)).Lines.Length) = 2,
                "a node's lines are carried");
         Two (2).First := 6;
         Tree.Details (2).Lines := Two;
         Snapshot := A11ykit.Compatibility.To_Semantic_Snapshot (Tree, Result);
         Check (A11y.Results.Succeeded (Result)
                and then A11y.Semantic_Snapshots.Metadata
                  (Snapshot, A11ykit.Compatibility.Node_Id_For_Index (Tree, 2)).Lines.Is_Empty,
                "lines past the text are left out");
         A11y.Semantic_Snapshots.Set_Lines (Snapshot, A11ykit.Compatibility.Node_Id_For_Index (Tree, 2), Two, Result);
         Check (Result.Status = A11y.Results.Invalid_Range, "and refused when set");
         Two (2).First := 4;
         A11y.Semantic_Snapshots.Set_Lines (Snapshot, A11y.Node_Ids.No_Node, Two, Result);
         Check (Result.Status = A11y.Results.Node_Unavailable, "a node not set has no lines");
         Tree.Details (2).Lines.Clear;
      end;

      --  An exact role gets what its contract asks of a node: a document
      --  its Document, an image its Image, a progress bar its Value.
      declare
         Exact : A11ykit.Tree.Accessibility_Tree;
         Exact_Snapshot : A11y.Semantic_Snapshots.Semantic_Snapshot;
         procedure Add (Role : A11y.Roles.Role) is
         begin
            Exact.Nodes.Append
              (A11ykit.Tree.Node'(Node_Role => A11ykit.Role_Unknown, Bounds => (0, 0, 10, 10),
                                  Name => To_Unbounded_String ("x"), Description => Null_Unbounded_String,
                                  Node_State => (Enabled => True, others => False),
                                  Parent => (if Exact.Nodes.Is_Empty then 0 else 1)));
            Exact.Details.Append (A11ykit.Tree.Detail'(Has_Exact_Role => True, Exact_Role => Role, others => <>));
         end Add;
      begin
         Add (A11y.Roles.Window);
         Add (A11y.Roles.Document);
         Add (A11y.Roles.Image);
         Add (A11y.Roles.Progress_Bar);
         Add (A11y.Roles.Table);
         Add (A11y.Roles.Link);
         Exact_Snapshot := A11ykit.Compatibility.To_Semantic_Snapshot (Exact, Result);
         Check (A11y.Results.Succeeded (Result), "a tree of exact roles converts");
         for Index in 1 .. 6 loop
            declare
               Meta : constant A11y.Semantic_Snapshots.Node_Metadata :=
                 A11y.Semantic_Snapshots.Metadata
                   (Exact_Snapshot, A11ykit.Compatibility.Node_Id_For_Index (Exact, Index));
            begin
               Check (A11y.Results.Succeeded
                        (A11y.Nodes.Validate_Contract (Meta.Role, Meta.States, Meta.Capabilities, Meta.Exposure)),
                      "an exact " & Meta.Role'Image & " meets its role's contract");
            end;
         end loop;
      end;

      declare
         S : A11y.Semantic_Snapshots.Semantic_Snapshot := Snapshot;
         Node : constant A11y.Node_Ids.Node_Id := A11ykit.Compatibility.Node_Id_For_Index (Tree, 2);
         Missing : constant A11y.Node_Ids.Node_Id := A11y.Node_Ids.From_Natural (900);
      begin
         A11y.Semantic_Snapshots.Set_Content (S, Node, "abc", 4, 0, 0, Result);
         Check (Result.Status = A11y.Results.Invalid_Range, "a caret past the text is refused");
         A11y.Semantic_Snapshots.Set_Content (S, Node, "abc", -2, 0, 0, Result);
         Check (Result.Status = A11y.Results.Invalid_Range, "a caret below -1 is refused");
         A11y.Semantic_Snapshots.Set_Content (S, Node, "abc", 1, 2, 1, Result);
         Check (Result.Status = A11y.Results.Invalid_Range, "a reversed selection is refused");
         A11y.Semantic_Snapshots.Set_Content (S, Node, "abc", 1, 1, 4, Result);
         Check (Result.Status = A11y.Results.Invalid_Range, "a selection past the text is refused");
         A11y.Semantic_Snapshots.Set_Content (S, Missing, "abc", 1, 0, 0, Result);
         Check (Result.Status = A11y.Results.Node_Unavailable, "content for a node not set is refused");
         A11y.Semantic_Snapshots.Set_Heading_Level (S, Missing, 1, Result);
         Check (Result.Status = A11y.Results.Node_Unavailable, "a level for a node not set is refused");
         A11y.Semantic_Snapshots.Set_Content (S, Node, "abc", -1, 1, 3, Result);
         Check (A11y.Results.Succeeded (Result)
                and then A11y.Semantic_Snapshots.Metadata (S, Node).Selection_Last = 3, "content is replaced");
      end;

      declare
         Valid : constant A11ykit.Tree.Accessibility_Tree :=
           A11ykit.Tree.With_Valid_Text
             ((Tree with delta Details =>
                 [1 => (Has_Content => True, Content => To_Unbounded_String ("a" & Character'Val (16#FF#)),
                        Value => To_Unbounded_String (Character'Val (16#C3#) & ""), others => <>)]));
      begin
         Check (A11ykit.Tree.Detail_Of (Valid, 1).Content = "a" & Character'Val (16#EF#) & Character'Val (16#BF#)
                & Character'Val (16#BD#), "content is made valid UTF-8");
         Check (Length (A11ykit.Tree.Detail_Of (Valid, 1).Value) = 3, "a value is made valid UTF-8");
         Check (not A11ykit.Tree.Detail_Of (Valid, 2).Has_Content, "a node past the details has none");
      end;
   end Test_Snapshot;

   procedure Test_Router is
      Session : constant A11y.Native_Identity.Backend_Session_Id := A11y.Native_Identity.Create_Session;
      Node    : constant A11y.Node_Ids.Node_Id := A11y.Node_Ids.From_Natural (3);
      Result  : A11y.Results.Result;
      Path    : constant Unbounded_String := A11y.Linux.ATSPi_Objects.Object_Path (Session, Node, Result);
      type Bundle_Access is access A11y.Linux.ATSPi_Method_Router.Snapshot_Bundle;
      Bundle  : constant Bundle_Access := new A11y.Linux.ATSPi_Method_Router.Snapshot_Bundle;
      Request : A11y.Linux.ATSPi_Method_Router.Method_Request;
      Routed  : A11y.Linux.ATSPi_Method_Router.Routed_Reply;
      Raw     : A11y.Linux.ATSPi_Requests.Request;
   begin
      while A11y.Linux.ATSPi_Requests.Pop (Raw) loop
         null;
      end loop;
      A11y.Semantic_Snapshots.Set_Node
        (Bundle.Accessible.Nodes, Node, A11y.Roles.Static_Text, "Hello world. Bye", "",
         A11y.States.Empty_State_Set, [A11y.Capabilities.Text => True, others => False],
         A11y.Nodes.Expose_Node, Result);
      A11y.Semantic_Snapshots.Set_Content (Bundle.Accessible.Nodes, Node, "Hello world. Bye", 3, 6, 11, Result);
      Bundle.Accessible.Use_Node_Metadata := True;

      Request.Session := Session;
      Request.Path := Path;
      Request.Requested_Interface := A11y.Linux.ATSPi_Objects.Text;
      Request.Method := To_Unbounded_String ("GetStringAtOffset");
      Request.Point := (X => 7, Y => 1);
      Routed := A11y.Linux.ATSPi_Method_Router.Dispatch (Request, Bundle.all);
      Check (Routed.Kind = A11y.Linux.ATSPi_Method_Router.Text_Range and then Routed.Text = "world. "
             and then Routed.Int32 = 6 and then Routed.UInt32 = 13, "the router answers a word from the node's text");

      Request.Method := To_Unbounded_String ("GetText");
      Request.Point := (X => 0, Y => -1);
      Routed := A11y.Linux.ATSPi_Method_Router.Dispatch (Request, Bundle.all);
      Check (Routed.Kind = A11y.Linux.ATSPi_Method_Router.Text_Wide_Text
             and then Routed.Text = "Hello world. Bye", "the router answers the node's whole text");

      Request.Method := To_Unbounded_String ("GetCharacterAtOffset");
      Request.Index := 4;
      Request.Point := (X => 0, Y => 0);
      Routed := A11y.Linux.ATSPi_Method_Router.Dispatch (Request, Bundle.all);
      Check (Routed.Kind = A11y.Linux.ATSPi_Method_Router.Text_Int32 and then Routed.Int32 = Character'Pos ('o'),
             "a one-argument method takes the index");

      Request.Method := To_Unbounded_String ("GetSelection");
      Request.Index := 0;
      Routed := A11y.Linux.ATSPi_Method_Router.Dispatch (Request, Bundle.all);
      Check (Routed.Kind = A11y.Linux.ATSPi_Method_Router.Text_Pair and then Routed.Int32 = 6
             and then Routed.UInt32 = 11, "the router answers the selection");

      Request.Method := To_Unbounded_String ("SetCaretOffset");
      Request.Index := 5;
      Routed := A11y.Linux.ATSPi_Method_Router.Dispatch (Request, Bundle.all);
      Check (Routed.Kind = A11y.Linux.ATSPi_Method_Router.Text_Boolean and then Routed.Boolean_Item,
             "the router accepts a caret move");
      Check (A11y.Linux.ATSPi_Requests.Pop (Raw) and then Raw.Kind = A11y.Linux.ATSPi_Requests.Set_Caret
             and then Raw.Node = Node and then Raw.First = 5, "a caret move reaches the application as a request");

      Request.Method := To_Unbounded_String ("SetSelection");
      Request.Point := (X => 0, Y => 2);
      Request.Index := 7;
      Routed := A11y.Linux.ATSPi_Method_Router.Dispatch (Request, Bundle.all);
      Check (Routed.Boolean_Item and then A11y.Linux.ATSPi_Requests.Pop (Raw)
             and then Raw.Kind = A11y.Linux.ATSPi_Requests.Select_Text and then Raw.First = 2 and then Raw.Last = 7,
             "a selection reaches the application as a request");

      Request.Method := To_Unbounded_String ("GetCharacterExtents");
      Request.Point := (X => 0, Y => 0);
      Routed := A11y.Linux.ATSPi_Method_Router.Dispatch (Request, Bundle.all);
      Check (Routed.Kind = A11y.Linux.ATSPi_Method_Router.Text_Extents, "the router answers extents");

      Request.Method := To_Unbounded_String ("GetDefaultAttributes");
      Routed := A11y.Linux.ATSPi_Method_Router.Dispatch (Request, Bundle.all);
      Check (Routed.Kind = A11y.Linux.ATSPi_Method_Router.Routed_Error, "a method not answered is an error");
      Check (not A11y.Linux.ATSPi_Requests.Pop (Raw), "a read asks nothing of the application");

      --  A heading's level is one of the node's attributes.
      A11y.Semantic_Snapshots.Set_Heading_Level (Bundle.Accessible.Nodes, Node, 3, Result);
      Request.Requested_Interface := A11y.Linux.ATSPi_Objects.Accessible;
      Request.Method := To_Unbounded_String ("GetAttributes");
      Routed := A11y.Linux.ATSPi_Method_Router.Dispatch (Request, Bundle.all);
      declare
         Level_Found : Boolean := False;
      begin
         for Item of Routed.Attributes loop
            Level_Found := Level_Found or else (Item.Key = "heading-level" and then Item.Value = "3");
         end loop;
         Check (Routed.Kind = A11y.Linux.ATSPi_Method_Router.Accessible_Attribute_Set and then Level_Found,
                "a node's heading level is among its attributes");
      end;
      Request.Requested_Interface := A11y.Linux.ATSPi_Objects.Text;

      --  The Text interface's properties, through the D-Bus boundary.
      declare
         Call  : A11y.Linux.ATSPi_DBus_Boundary.DBus_Method_Call;
         Reply : A11y.Linux.ATSPi_DBus_Boundary.DBus_Method_Reply;
      begin
         Call.Session := Session;
         Call.Object_Path := Path;
         Call.Interface_Name := To_Unbounded_String ("org.freedesktop.DBus.Properties");
         Call.Method_Name := To_Unbounded_String ("Get");
         Call.Attribute := To_Unbounded_String
           (A11y.Linux.ATSPi_Objects.Interface_Name (A11y.Linux.ATSPi_Objects.Text));
         Call.Attribute_2 := To_Unbounded_String ("CharacterCount");
         Reply := A11y.Linux.ATSPi_DBus_Boundary.Dispatch_Call (Call, Bundle.all);
         Check (Reply.Kind = A11y.Linux.ATSPi_DBus_Boundary.Method_Reply and then Reply.Int32 = 16,
                "CharacterCount is the node's length");
         Call.Attribute_2 := To_Unbounded_String ("CaretOffset");
         Reply := A11y.Linux.ATSPi_DBus_Boundary.Dispatch_Call (Call, Bundle.all);
         Check (Reply.Kind = A11y.Linux.ATSPi_DBus_Boundary.Method_Reply and then Reply.Int32 = 3,
                "CaretOffset is the node's caret");
         Call.Object_Path := A11y.Linux.ATSPi_Objects.Object_Path (Session, A11y.Node_Ids.From_Natural (4), Result);
         Check (A11y.Results.Succeeded (Result), "another node has a path");
         Reply := A11y.Linux.ATSPi_DBus_Boundary.Dispatch_Call (Call, Bundle.all);
         Check (Reply.Kind = A11y.Linux.ATSPi_DBus_Boundary.Error_Reply, "a node without text has no caret");
      end;
   end Test_Router;

   procedure Test_Messages is
      function Signature (Kind : A11y.Linux.ATSPi_Method_Router.Routed_Reply_Kind) return String
        renames A11y.Linux.DBus_Messages.Method_Return_Body_Signature;
      Result   : A11y.Results.Result;
      Outgoing : A11y.Linux.DBus_Messages.Outgoing_Message;
      Bytes    : Unbounded_String;
      NUL      : constant Character := Character'Val (0);
   begin
      --  GetText (0, -1), as clients ask for a text to its end: the -1
      --  travels as 16#FFFF_FFFF# and decodes signed.
      declare
         Call_Result : A11y.Results.Result;
         Message : constant A11y.Linux.DBus_Messages.Outgoing_Message :=
           A11y.Linux.DBus_Messages.Build_Method_Call_Point
             (Object_Path    => To_Unbounded_String ("/org/a11y/atspi/accessible/1"),
              Interface_Name => To_Unbounded_String
                (A11y.Linux.ATSPi_Objects.Interface_Name (A11y.Linux.ATSPi_Objects.Text)),
              Member_Name    => To_Unbounded_String ("GetText"),
              Argument       => (X => 0, Y => -1),
              Serial         => 9,
              Result         => Call_Result);
         Envelope : constant A11y.Linux.DBus_Messages.Transport_Envelope :=
           A11y.Linux.DBus_Messages.Build_Transport_Envelope (Message, Call_Result);
         Packet : constant A11y.Linux.DBus_Messages.Transport_Packet :=
           A11y.Linux.DBus_Messages.Build_Transport_Packet (Envelope, Call_Result);
         Decoded : constant A11y.Linux.DBus_Messages.Incoming_Call :=
           A11y.Linux.DBus_Messages.Decode_Incoming_Call
             (A11y.Native_Identity.Create_Session, Packet.Bytes, Call_Result);
      begin
         Check (A11y.Results.Succeeded (Call_Result)
                and then Decoded.Call.Point.X = 0 and then Decoded.Call.Point.Y = -1
                and then Decoded.Call.Index = 0 and then Decoded.Call.Count = 0,
                "a negative text offset decodes signed");
      end;
      --  GetRangeExtents (0, 35, 1), as a screen reader sends it: three
      --  integers come through framing and decoding whole.
      declare
         Call_Result : A11y.Results.Result;
         Message : constant A11y.Linux.DBus_Messages.Outgoing_Message :=
           A11y.Linux.DBus_Messages.Build_Method_Call_Point
             (Object_Path    => To_Unbounded_String ("/org/a11y/atspi/accessible/1"),
              Interface_Name => To_Unbounded_String
                (A11y.Linux.ATSPi_Objects.Interface_Name (A11y.Linux.ATSPi_Objects.Text)),
              Member_Name    => To_Unbounded_String ("GetRangeExtents"),
              Argument       => (X => 0, Y => 35),
              Serial         => 10,
              Result         => Call_Result);
         Envelope : constant A11y.Linux.DBus_Messages.Transport_Envelope :=
           (A11y.Linux.DBus_Messages.Build_Transport_Envelope (Message, Call_Result)
            with delta Body_Signature => To_Unbounded_String ("iiu"), Body_UInt32_Argument => 1);
         Packet : constant A11y.Linux.DBus_Messages.Transport_Packet :=
           A11y.Linux.DBus_Messages.Build_Transport_Packet (Envelope, Call_Result);
         Framed : constant Boolean := A11y.Results.Succeeded (Call_Result);
         Decoded : constant A11y.Linux.DBus_Messages.Incoming_Call :=
           A11y.Linux.DBus_Messages.Decode_Incoming_Call
             (A11y.Native_Identity.Create_Session, Packet.Bytes, Call_Result);
      begin
         Check (Framed and then A11y.Results.Succeeded (Call_Result)
                and then Decoded.Call.Point.X = 0 and then Decoded.Call.Point.Y = 35
                and then Decoded.Call.Index = 1,
                "three integers decode: " & Call_Result.Status'Image);
      end;
      Check (Signature (A11y.Linux.ATSPi_Method_Router.Text_Range) = "sii"
             and then Signature (A11y.Linux.ATSPi_Method_Router.Text_Int32) = "i"
             and then Signature (A11y.Linux.ATSPi_Method_Router.Text_Pair) = "ii"
             and then Signature (A11y.Linux.ATSPi_Method_Router.Text_Boolean) = "b"
             and then Signature (A11y.Linux.ATSPi_Method_Router.Text_Extents) = "iiii",
             "text replies have AT-SPI's signatures");
      Outgoing :=
        (Kind => A11y.Linux.DBus_Messages.Method_Return, Serial => 5, Reply_Serial => 4,
         Status => A11y.Results.Success, Routed_Kind => A11y.Linux.ATSPi_Method_Router.Text_Range,
         Payload_Text => To_Unbounded_String ("ab"), Payload_Int32 => 2, Payload_UInt32 => 4, others => <>);
      Bytes := A11y.Linux.DBus_Messages.Method_Return_Payload_Bytes (Outgoing, Result);
      Check (A11y.Results.Succeeded (Result)
             and then To_String (Bytes) = Character'Val (2) & NUL & NUL & NUL & "ab" & NUL & NUL
               & Character'Val (2) & NUL & NUL & NUL & Character'Val (4) & NUL & NUL & NUL,
             "a text run is encoded as a string and two integers");
      Outgoing := (Outgoing with delta Routed_Kind => A11y.Linux.ATSPi_Method_Router.Text_Pair);
      Bytes := A11y.Linux.DBus_Messages.Method_Return_Payload_Bytes (Outgoing, Result);
      Check (Length (Bytes) = 8, "a pair is two integers");
      Outgoing := (Outgoing with delta Routed_Kind => A11y.Linux.ATSPi_Method_Router.Text_Int32);
      Bytes := A11y.Linux.DBus_Messages.Method_Return_Payload_Bytes (Outgoing, Result);
      Check (Length (Bytes) = 4, "an integer is four bytes");
      Outgoing := (Outgoing with delta Routed_Kind => A11y.Linux.ATSPi_Method_Router.Text_Boolean,
                   Payload_Boolean => True);
      Bytes := A11y.Linux.DBus_Messages.Method_Return_Payload_Bytes (Outgoing, Result);
      Check (Length (Bytes) = 4 and then Element (Bytes, 1) = Character'Val (1), "a flag is a boolean");
      Outgoing := (Outgoing with delta Routed_Kind => A11y.Linux.ATSPi_Method_Router.Text_Extents,
                   Payload_Bounds => (Origin => (X => 1, Y => 2), Extent => (Width => 3, Height => 4)));
      Bytes := A11y.Linux.DBus_Messages.Method_Return_Payload_Bytes (Outgoing, Result);
      Check (Length (Bytes) = 16 and then Element (Bytes, 13) = Character'Val (4), "extents are four integers");

      --  An announcement speaks its text, politely or not.
      Outgoing :=
        (Kind => A11y.Linux.DBus_Messages.Signal_Message, Serial => 9, Reply_Serial => 0,
         Status => A11y.Results.Success, Object_Path => To_Unbounded_String ("/p/2"),
         Event_Name => To_Unbounded_String ("object:announcement"), Detail1 => 2,
         Has_Any_Text => True, Any_Text => To_Unbounded_String ("Page 3"), others => <>);
      declare
         Envelope : constant A11y.Linux.DBus_Messages.Transport_Envelope :=
           A11y.Linux.DBus_Messages.Build_Transport_Envelope (Outgoing, Result);
         Want : constant String :=
           NUL & NUL & NUL & NUL & NUL & NUL & NUL & NUL & Character'Val (2) & NUL & NUL & NUL
           & NUL & NUL & NUL & NUL & Character'Val (1) & "s" & NUL & NUL
           & Character'Val (6) & NUL & NUL & NUL & "Page 3" & NUL;
      begin
         Check (A11y.Results.Succeeded (Result) and then To_String (Envelope.Member_Name) = "Announcement"
                and then Length (Envelope.Body_Bytes) >= Want'Length
                and then Slice (Envelope.Body_Bytes, 1, Want'Length) = Want,
                "an announcement carries its politeness and its text");
      end;
   end Test_Messages;

   procedure Test_Hosts is
      Flat : A11y.Hosts.Node_Vectors.Vector;
      Item : A11y.Hosts.Request;
   begin
      Flat.Append
        (A11y.Hosts.Node'(Role => A11y.Roles.Window, Bounds => (Origin => (0, 0), Extent => (100, 100)),
          Name => To_Unbounded_String ("Book"),
          States => A11y.States.With_State (A11y.States.Empty_State_Set, A11y.States.Enabled),
          others => <>));
      Flat.Append
        (A11y.Hosts.Node'(Role => A11y.Roles.Heading, Bounds => (Origin => (0, 0), Extent => (100, 10)),
          Name => To_Unbounded_String ("One"),
          States => A11y.States.With_State (A11y.States.Empty_State_Set, A11y.States.Enabled),
          Has_Content => True, Content => To_Unbounded_String ("One"), Level => 1, others => <>));
      A11y.Hosts.Start;
      A11y.Hosts.Publish (A11y.Hosts.Nested (Flat));
      Check (A11y.Hosts.Last_Publish_Status = A11y.Results.Success, "a tree with text and levels is published");
      A11y.Hosts.Announce ("Page 2");
      A11y.Hosts.Announce ("Found", A11y.Hosts.Assertive);
      A11y.Hosts.Announce ("");
      declare
         Waiting : constant Boolean := A11y.Hosts.Next_Request (Item);
      begin
         Check (not Waiting and then Item.Node = 0, "announcing asks nothing of the application");
      end;
      --  A screen reader's requests, of both kinds and interleaved: each
      --  function answers its own, in the order they were asked.
      for Run_End in 2 .. 3 loop
         A11y.Linux.ATSPi_Requests.Push
           ((Kind => A11y.Linux.ATSPi_Requests.Select_Text, Node => A11y.Node_Ids.From_Natural (3),
             First => 1, Last => Run_End));
         A11y.Linux.ATSPi_Requests.Push
           ((Kind => A11y.Linux.ATSPi_Requests.Activate, Node => A11y.Node_Ids.From_Natural (3),
             others => <>));
      end loop;
      A11y.Linux.ATSPi_Requests.Push
        ((Kind => A11y.Linux.ATSPi_Requests.Set_Caret, Node => A11y.Node_Ids.From_Natural (3), First => 2,
          Last => 0));
      declare
         Text : A11y.Hosts.Text_Request;
         Plain_Count, Text_Count : Natural := 0;
         Order : Unbounded_String;
      begin
         while A11y.Hosts.Next_Request (Item) loop
            Plain_Count := Plain_Count + 1;
            Check (A11y.Hosts."=" (Item.Kind, A11y.Hosts.Activate_Request), "a plain request keeps its kind");
         end loop;
         while A11y.Hosts.Next_Text_Request (Text) loop
            Text_Count := Text_Count + 1;
            Append (Order, (if A11y.Hosts."=" (Text.Kind, A11y.Hosts.Select_Text_Request) then "S" else "C")
                    & Text.Last'Image);
         end loop;
         Check (Plain_Count = 2, "plain requests come from Next_Request only");
         Check (Text_Count = 3 and then To_String (Order) = "S 2S 3C 0",
                "text requests wait for Next_Text_Request, in order, with their runs");
      end;
      A11y.Hosts.Stop;
   end Test_Hosts;

   --  Windows and macOS count a node's text in UTF-16 code units.
   procedure Test_UTF16 is
      use Ada.Strings.Wide_Wide_Unbounded;
      Text : constant Unbounded_Wide_Wide_String :=
        To_Unbounded_Wide_Wide_String
          ("a" & Wide_Wide_Character'Val (16#E9#) & Wide_Wide_Character'Val (16#1F600#) & "b");
      Plain : constant Unbounded_Wide_Wide_String := To_Unbounded_Wide_Wide_String ("abc");
   begin
      Check (A11y.UTF16_Text.To_UTF16 (Text, 0) = 0 and then A11y.UTF16_Text.To_UTF16 (Text, 2) = 2,
             "a character below U+10000 is one code unit");
      Check (A11y.UTF16_Text.To_UTF16 (Text, 3) = 4, "a character past U+FFFF is two code units");
      Check (A11y.UTF16_Text.To_UTF16 (Text, 9) = 5, "past the end is the length in code units");
      Check (A11y.UTF16_Text.From_UTF16 (Text, 2) = 2 and then A11y.UTF16_Text.From_UTF16 (Text, 3) = 2,
             "either half of a surrogate pair is the character it makes");
      Check (A11y.UTF16_Text.From_UTF16 (Text, 4) = 3, "after the pair comes the next character");
      Check (A11y.UTF16_Text.From_UTF16 (Text, 5) = 4 and then A11y.UTF16_Text.From_UTF16 (Text, 50) = 4,
             "at or past the end is the length in characters");
      Check (A11y.UTF16_Text.From_UTF16 (Plain, 1) = 1 and then A11y.UTF16_Text.To_UTF16 (Plain, 1) = 1,
             "plain text counts the same either way");
      Check (A11y.UTF16_Text.UTF8_Prefix (Text, 100)'Length = 8, "the whole text fits");
      Check (A11y.UTF16_Text.UTF8_Prefix (Text, 7)'Length = 7 and then A11y.UTF16_Text.UTF8_Prefix (Text, 6)'Length = 3,
             "a character that would not fit is left out whole");
      Check (A11y.UTF16_Text.UTF8_Prefix (Text, 2) = "a", "cut before a two-byte character");
      Check (A11y.UTF16_Text.UTF8_Prefix (Text, 0) = "", "nothing fits in nothing");
   end Test_UTF16;

   --  A node's text in lines: "Hello " at (5, 7), "world. " at (5, 16),
   --  "Bye" at (5, 25), each 40 wide and 9 high.
   function Lined return A11y.Text_Lines.Line_Vectors.Vector is
      Result : A11y.Text_Lines.Line_Vectors.Vector;
   begin
      Result.Append (A11y.Text_Lines.Line'(0, (Origin => (X => 5, Y => 7), Extent => (Width => 40, Height => 9))));
      Result.Append (A11y.Text_Lines.Line'(6, (Origin => (X => 5, Y => 16), Extent => (Width => 30, Height => 9))));
      Result.Append (A11y.Text_Lines.Line'(13, (Origin => (X => 5, Y => 25), Extent => (Width => 20, Height => 9))));
      return Result;
   end Lined;

   procedure Test_Lines is
      Lines : constant A11y.Text_Lines.Line_Vectors.Vector := Lined;
      Whole : constant A11y.Geometry.Rectangle := (Origin => (X => 1, Y => 2), Extent => (Width => 3, Height => 4));
      Box : A11y.Geometry.Rectangle;
      First, Last : Natural;
      Bad : A11y.Text_Lines.Line_Vectors.Vector := Lines;
      Asked : A11y.Linux.ATSPi_Node_Text.Move;
      Reply : A11y.Linux.ATSPi_Node_Text.Reply;
      With_Lines : constant A11y.Semantic_Snapshots.Node_Metadata := (Meta with delta Lines => Lines);
      function Ask (Method : String; A, B, C : Integer := 0) return A11y.Linux.ATSPi_Node_Text.Reply is
        (A11y.Linux.ATSPi_Node_Text.Handle (Method, A, B, C, With_Lines, Asked));
   begin
      Check (A11y.Text_Lines.Valid (Lines, 16) and then A11y.Text_Lines.Valid (Bad, 13)
             and then not A11y.Text_Lines.Valid (Bad, 12), "lines fit a text as long as their last start");
      Bad (2).First := 0;
      Check (not A11y.Text_Lines.Valid (Bad, 16), "each line starts after the one before");
      Bad := Lines;
      Bad (1).First := 1;
      Check (not A11y.Text_Lines.Valid (Bad, 16), "the first line starts the text");
      Bad.Clear;
      for I in 0 .. A11y.Text_Lines.Max_Lines loop
         Bad.Append (A11y.Text_Lines.Line'(First => I, others => <>));
      end loop;
      Check (not A11y.Text_Lines.Valid (Bad, 1_000), "at most Max_Lines lines");
      Check (A11y.Text_Lines.Line_Of (Lines, 0) = 1 and then A11y.Text_Lines.Line_Of (Lines, 5) = 1
             and then A11y.Text_Lines.Line_Of (Lines, 6) = 2 and then A11y.Text_Lines.Line_Of (Lines, 99) = 3,
             "the line of an offset, the last past the end");
      Check (A11y.Text_Lines.Line_Of (A11y.Text_Lines.Line_Vectors.Empty_Vector, 3) = 0, "no lines, no line");
      A11y.Text_Lines.Run (Lines, 2, 16, First, Last);
      Check (First = 6 and then Last = 13, "a line runs to the next");
      A11y.Text_Lines.Run (Lines, 3, 16, First, Last);
      Check (First = 13 and then Last = 16, "the last to the end");
      A11y.Text_Lines.Run (Lines, 4, 16, First, Last);
      Check (First = 16 and then Last = 16, "past the last, the end");
      Box := A11y.Text_Lines.Extents (Lines, 7, 8, Whole);
      Check (Box.Origin.Y = 16 and then Box.Extent.Width = 30 and then Box.Extent.Height = 9,
             "a character's line");
      Box := A11y.Text_Lines.Extents (Lines, 2, 14, Whole);
      Check (Box.Origin.X = 5 and then Box.Origin.Y = 7 and then Box.Extent.Width = 40
             and then Box.Extent.Height = 27, "a run over three lines, around them");
      Box := A11y.Text_Lines.Extents (Lines, 6, 13, Whole);
      Check (Box.Origin.Y = 16 and then Box.Extent.Height = 9, "a whole line, not the next");
      Box := A11y.Text_Lines.Extents (Lines, 13, 13, Whole);
      Check (Box.Origin.Y = 25, "an empty run, its line");
      Check (A11y.Text_Lines.Extents (A11y.Text_Lines.Line_Vectors.Empty_Vector, 0, 3, Whole) = Whole,
             "no lines, the whole");
      Check (A11y.Text_Lines.Offset_At (Lines, 10, 20) = 6 and then A11y.Text_Lines.Offset_At (Lines, 40, 20) = -1
             and then A11y.Text_Lines.Offset_At (Lines, 5, 34) = -1
             and then A11y.Text_Lines.Offset_At (Lines, 5, 7) = 0, "the line at a point, none beside them");
      Check (A11y.Text_Lines.Offset_At (Lines, 45, 10) = -1 and then A11y.Text_Lines.Offset_At (Lines, 44, 10) = 0
             and then A11y.Text_Lines.Offset_At (Lines, 10, 6) = -1,
             "none on a line's right edge or above the first");
      --  Over AT-SPI.
      Reply := Ask ("GetStringAtOffset", 7, 3);
      Check (Reply.First = 6 and then Reply.Last = 13 and then Reply.Text = "world. ", "a line of the lines");
      Reply := Ask ("GetTextAtOffset", 14, 5);
      Check (Reply.First = 13 and then Reply.Last = 16, "by its boundary type");
      Reply := Ask ("GetTextBeforeOffset", 14, 5);
      Check (Reply.First = 6 and then Reply.Last = 13, "the line before");
      Reply := Ask ("GetTextAfterOffset", 2, 5);
      Check (Reply.First = 6 and then Reply.Last = 13, "the line after");
      Reply := Ask ("GetStringAtOffset", 7, 1);
      Check (Reply.First = 6 and then Reply.Last = 13, "words are words still");
      Reply := Ask ("GetCharacterExtents", 14, 0);
      Check (Reply.Bounds.Origin.Y = 25 and then Reply.Bounds.Extent.Width = 20, "a character's extents, its line's");
      Reply := Ask ("GetRangeExtents", 8, 2, 0);
      Check (Reply.Bounds.Origin.Y = 7 and then Reply.Bounds.Extent.Height = 18, "a run's, around its lines");
      Check (Ask ("GetOffsetAtPoint", 10, 30, 0).First = 13, "the offset at a point, its line's start");
   end Test_Lines;

   procedure Run is
   begin
      Test_UTF16;
      Test_Lines;
      Test_Runs;
      Test_Methods;
      Test_Snapshot;
      Test_Router;
      Test_Messages;
      Test_Hosts;
   end Run;

end A11y_Text_Tests;
