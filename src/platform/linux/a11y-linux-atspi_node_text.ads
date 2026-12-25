with Ada.Strings.Unbounded;

with A11y.Geometry;
with A11y.Semantic_Snapshots;

--  The AT-SPI Text interface of a node that shows text, answered from the
--  node's own metadata: its content, caret and selection. A screen reader
--  reads a document through it, by character, word, sentence or line, and
--  moves the caret or the selection with it; such a move is handed to the
--  application as a request, which answers it by publishing again.
package A11y.Linux.ATSPi_Node_Text is

   type Reply_Kind is
     (Int_Reply,      --  i: First
      Pair_Reply,     --  ii: First, Last
      Range_Reply,    --  sii: Text, First, Last
      Boolean_Reply,  --  b: Flag
      String_Reply,   --  s: Text
      Extents_Reply,  --  iiii: Bounds
      Unsupported);   --  Not a method this answers.

   type Reply is record
      Kind   : Reply_Kind := Unsupported;
      Text   : Ada.Strings.Unbounded.Unbounded_String;  --  UTF-8
      First  : Integer := 0;
      Last   : Integer := 0;
      Flag   : Boolean := False;
      Bounds : A11y.Geometry.Rectangle := A11y.Geometry.Empty_Rectangle;
   end record;

   --  What a call asked of the application: move the caret to First, or
   --  select [First, Last) (an empty run clears the selection).
   type Move_Kind is (No_Move, Move_Caret, Move_Selection);

   type Move is record
      Kind  : Move_Kind := No_Move;
      First : Natural := 0;
      Last  : Natural := 0;
   end record;

   --  Answer Method of the Text interface for a node with Meta.
   --
   --  @param Method The member called.
   --  @param A The first integer argument (an offset, a selection number).
   --  @param B The second (an offset, a granularity, a boundary type).
   --  @param C The third (an offset or a coordinate type).
   --  @param Meta The node's metadata.
   --  @param Asked The move the call asks for, if any.
   --  @return The reply; Unsupported for a method not answered here.
   function Handle
     (Method : String;
      A, B, C : Integer;
      Meta   : A11y.Semantic_Snapshots.Node_Metadata;
      Asked  : out Move)
      return Reply;

   --  The run of Text around Offset at a granularity: 0 a character, 1 a
   --  word, 2 a sentence, 3 a line, 4 a paragraph, as GetStringAtOffset
   --  counts them. A word or sentence runs on through the spaces after it.
   --
   --  @param Text The node's text.
   --  @param Offset A character offset in it.
   --  @param Granularity The granularity.
   --  @param First The run's first offset.
   --  @param Last The offset past the run.
   procedure Run_At
     (Text        : Wide_Wide_String;
      Offset      : Natural;
      Granularity : Natural;
      First       : out Natural;
      Last        : out Natural);

end A11y.Linux.ATSPi_Node_Text;
