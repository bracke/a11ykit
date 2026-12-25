with Ada.Containers.Vectors;

with A11y.Geometry;

--  The lines a node's text is laid out in, for a screen reader to read by
--  line and to find where a run of the text is drawn. A node without lines
--  is one line, drawn in its own rectangle.
package A11y.Text_Lines is

   --  A line: the character it starts at, and where it is drawn, in the
   --  node's coordinates (those of its rectangle). It runs to the next
   --  line's First, the last to the end of the text.
   type Line is record
      First  : Natural := 0;
      Bounds : A11y.Geometry.Rectangle := A11y.Geometry.Empty_Rectangle;
   end record;

   package Line_Vectors is new Ada.Containers.Vectors (Index_Type => Positive, Element_Type => Line);

   --  At most this many lines are kept for a node; the last of them runs on
   --  to the end of the text.
   Max_Lines : constant := 256;

   --  Whether Lines are lines of a text of Length characters: the first at
   --  0, each after the one before, none past the end, at most Max_Lines.
   function Valid (Lines : Line_Vectors.Vector; Length : Natural) return Boolean;

   --  The line holding character Offset (the last for an offset past the
   --  end), 0 for no lines.
   function Line_Of (Lines : Line_Vectors.Vector; Offset : Natural) return Natural;

   --  Line Index's characters [First, Last) in a text of Length characters.
   procedure Run
     (Lines  : Line_Vectors.Vector;
      Index  : Positive;
      Length : Natural;
      First  : out Natural;
      Last   : out Natural);

   --  Where the characters [First, Last) are drawn: the smallest rectangle
   --  around the lines they take, or around the line of First for an empty
   --  run. Whole, where there are no lines.
   function Extents
     (Lines       : Line_Vectors.Vector;
      First, Last : Natural;
      Whole       : A11y.Geometry.Rectangle)
      return A11y.Geometry.Rectangle;

   --  The first character of the line drawn over X, Y; -1 where none is.
   function Offset_At (Lines : Line_Vectors.Vector; X, Y : A11y.Geometry.Coordinate) return Integer;

end A11y.Text_Lines;
