with Ada.Characters.Wide_Wide_Latin_1;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;
with Ada.Strings.Wide_Wide_Unbounded;
with Ada.Wide_Wide_Characters.Handling;

with A11y.Text_Lines;

package body A11y.Linux.ATSPi_Node_Text is

   package L renames Ada.Characters.Wide_Wide_Latin_1;

   function Is_Blank (C : Wide_Wide_Character) return Boolean is
     (Ada.Wide_Wide_Characters.Handling.Is_Space (C) or else C in L.HT | L.LF | L.CR | L.FF);

   function Ends_Sentence (C : Wide_Wide_Character) return Boolean is
     (C in '.' | '!' | '?' | Wide_Wide_Character'Val (16#2026#) | Wide_Wide_Character'Val (16#3002#));

   --  Characters that may close a sentence after its terminator: quotes and
   --  brackets.
   function Closes (C : Wide_Wide_Character) return Boolean is
     (C in '"' | ''' | ')' | ']' | Wide_Wide_Character'Val (16#2019#) | Wide_Wide_Character'Val (16#201D#)
         | Wide_Wide_Character'Val (16#00BB#));

   procedure Run_At
     (Text        : Wide_Wide_String;
      Offset      : Natural;
      Granularity : Natural;
      First       : out Natural;
      Last        : out Natural)
   is
      N : constant Natural := Text'Length;

      function Ch (K : Natural) return Wide_Wide_Character is (Text (Text'First + K));

      --  Does a unit of the granularity begin at offset K (0 < K < N)?
      function Starts (K : Natural) return Boolean is
      begin
         case Granularity is
            when 1 =>
               return Is_Blank (Ch (K - 1)) and then not Is_Blank (Ch (K));
            when 2 =>
               if Is_Blank (Ch (K)) or else not Is_Blank (Ch (K - 1)) then
                  return False;
               end if;
               --  After the blanks that follow a terminator and its closers.
               declare
                  J : Natural := K - 1;
               begin
                  while J > 0 and then Is_Blank (Ch (J)) loop
                     J := J - 1;
                  end loop;
                  while J > 0 and then Closes (Ch (J)) loop
                     J := J - 1;
                  end loop;
                  return Ends_Sentence (Ch (J)) or else Ch (K - 1) = L.LF;
               end;
            when 3 =>
               return Ch (K - 1) = L.LF;
            when others =>
               return False;
         end case;
      end Starts;

      Here : constant Natural := Natural'Min (Offset, N);
   begin
      if N = 0 then
         First := 0;
         Last := 0;
         return;
      elsif Granularity = 0 then
         First := Natural'Min (Here, N - 1);
         Last := First + 1;
         return;
      elsif Granularity > 3 then
         First := 0;
         Last := N;
         return;
      end if;

      --  The unit holding Here; past the end, the last one.
      First := Natural'Min (Here, N - 1);
      while First > 0 and then not Starts (First) loop
         First := First - 1;
      end loop;
      Last := First + 1;
      while Last < N and then not Starts (Last) loop
         Last := Last + 1;
      end loop;
   end Run_At;

   function Handle
     (Method : String;
      A, B, C : Integer;
      Meta   : A11y.Semantic_Snapshots.Node_Metadata;
      Asked  : out Move)
      return Reply
   is
      Text : constant Wide_Wide_String :=
        Ada.Strings.Wide_Wide_Unbounded.To_Wide_Wide_String (Meta.Content);
      N : constant Natural := Text'Length;

      function Clamp (Offset : Integer) return Natural is
        (if Offset < 0 then 0 elsif Offset > N then N else Offset);

      function UTF_8 (First, Last : Natural) return Ada.Strings.Unbounded.Unbounded_String is
        (Ada.Strings.Unbounded.To_Unbounded_String
           (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode
              (Text (Text'First + First .. Text'First + Last - 1))));

      function Run (First, Last : Natural) return Reply is
        ((Kind => Range_Reply, Text => UTF_8 (First, Last), First => First, Last => Last, others => <>));

      Selected : constant Boolean := Meta.Selection_Last > Meta.Selection_First;

      --  GetTextAtOffset's boundary types, as granularities.
      function Granularity_Of (Boundary : Integer) return Natural is
        (case Boundary is
            when 1 | 2 => 1,
            when 3 | 4 => 2,
            when 5 | 6 => 3,
            when others => 0);

      --  The unit at Offset: a line of Meta's lines, where it has them.
      procedure Unit_At (Offset : Natural; Granularity : Natural; First, Last : out Natural) is
      begin
         if Granularity = 3 and then not Meta.Lines.Is_Empty then
            A11y.Text_Lines.Run (Meta.Lines, A11y.Text_Lines.Line_Of (Meta.Lines, Offset), N, First, Last);
         else
            Run_At (Text, Offset, Granularity, First, Last);
         end if;
      end Unit_At;

      First, Last : Natural;
   begin
      Asked := (others => <>);
      if Method = "GetText" then
         declare
            Stop  : constant Natural := (if B < 0 then N else Clamp (B));
            Start : constant Natural := Natural'Min (Clamp (A), Stop);
         begin
            return (Kind => String_Reply, Text => UTF_8 (Start, Stop), others => <>);
         end;
      elsif Method = "GetCharacterCount" then
         return (Kind => Int_Reply, First => N, others => <>);
      elsif Method = "GetCaretOffset" then
         return (Kind => Int_Reply, First => Meta.Caret, others => <>);
      elsif Method = "GetCharacterAtOffset" then
         return
           (Kind  => Int_Reply,
            First => (if A in 0 .. N - 1 then Wide_Wide_Character'Pos (Text (Text'First + A)) else 0),
            others => <>);
      elsif Method = "GetStringAtOffset" then
         if A < 0 or else A > N then
            return Run (0, 0);
         end if;
         Unit_At (A, Natural'Max (B, 0), First, Last);
         return Run (First, Last);
      elsif Method = "GetTextAtOffset"
        or else Method = "GetTextBeforeOffset"
        or else Method = "GetTextAfterOffset"
      then
         if A < 0 or else A > N then
            return Run (0, 0);
         end if;
         Unit_At (A, Granularity_Of (B), First, Last);
         if Method = "GetTextBeforeOffset" then
            if First = 0 then
               return Run (0, 0);
            end if;
            Unit_At (First - 1, Granularity_Of (B), First, Last);
         elsif Method = "GetTextAfterOffset" then
            if Last >= N then
               return Run (N, N);
            end if;
            Unit_At (Last, Granularity_Of (B), First, Last);
         end if;
         return Run (First, Last);
      elsif Method = "GetNSelections" then
         return (Kind => Int_Reply, First => (if Selected then 1 else 0), others => <>);
      elsif Method = "GetSelection" then
         return
           (if A = 0 and then Selected
            then (Kind => Pair_Reply, First => Meta.Selection_First, Last => Meta.Selection_Last, others => <>)
            else (Kind => Pair_Reply, First => 0, Last => 0, others => <>));
      elsif Method = "SetCaretOffset" then
         if A < 0 or else A > N then
            return (Kind => Boolean_Reply, Flag => False, others => <>);
         end if;
         Asked := (Kind => Move_Caret, First => A, Last => A);
         return (Kind => Boolean_Reply, Flag => True, others => <>);
      elsif Method = "SetSelection" or else Method = "AddSelection" then
         declare
            Start : constant Integer := (if Method = "AddSelection" then A else B);
            Stop  : constant Integer := (if Method = "AddSelection" then B else C);
         begin
            if (Method = "SetSelection" and then A /= 0) or else Start < 0 or else Stop < 0 then
               return (Kind => Boolean_Reply, Flag => False, others => <>);
            end if;
            Asked :=
              (Kind  => Move_Selection,
               First => Natural'Min (Clamp (Start), Clamp (Stop)),
               Last  => Natural'Max (Clamp (Start), Clamp (Stop)));
            return (Kind => Boolean_Reply, Flag => True, others => <>);
         end;
      elsif Method = "RemoveSelection" then
         if A /= 0 or else not Selected then
            return (Kind => Boolean_Reply, Flag => False, others => <>);
         end if;
         Asked := (Kind => Move_Selection, First => 0, Last => 0);
         return (Kind => Boolean_Reply, Flag => True, others => <>);
      elsif Method = "GetCharacterExtents" then
         --  The rectangle of the character's line; the node's, without lines.
         return (Kind => Extents_Reply,
                 Bounds => A11y.Text_Lines.Extents (Meta.Lines, Clamp (A), Clamp (A) + 1, Meta.Bounds.Value),
                 others => <>);
      elsif Method = "GetRangeExtents" then
         return (Kind => Extents_Reply,
                 Bounds => A11y.Text_Lines.Extents
                   (Meta.Lines, Natural'Min (Clamp (A), Clamp (B)), Natural'Max (Clamp (A), Clamp (B)),
                    Meta.Bounds.Value),
                 others => <>);
      elsif Method = "GetOffsetAtPoint" then
         --  The start of the line there.
         return (Kind => Int_Reply,
                 First => A11y.Text_Lines.Offset_At
                   (Meta.Lines, A11y.Geometry.Coordinate (A), A11y.Geometry.Coordinate (B)),
                 others => <>);
      else
         return (Kind => Unsupported, others => <>);
      end if;
   end Handle;

end A11y.Linux.ATSPi_Node_Text;
