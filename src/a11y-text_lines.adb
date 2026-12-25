package body A11y.Text_Lines is

   use type A11y.Geometry.Coordinate;
   use type A11y.Geometry.Length;

   function Valid (Lines : Line_Vectors.Vector; Length : Natural) return Boolean is
   begin
      if Lines.Is_Empty then
         return True;
      elsif Natural (Lines.Length) > Max_Lines or else Lines.First_Element.First /= 0 then
         return False;
      end if;
      for Index in Lines.First_Index + 1 .. Lines.Last_Index loop
         if Lines (Index).First <= Lines (Index - 1).First or else Lines (Index).First > Length then
            return False;
         end if;
      end loop;
      return True;
   end Valid;

   function Line_Of (Lines : Line_Vectors.Vector; Offset : Natural) return Natural is
      Result : Natural := 0;
   begin
      for Index in Lines.First_Index .. Lines.Last_Index loop
         exit when Lines (Index).First > Offset;
         Result := Index;
      end loop;
      return (if Result = 0 and then not Lines.Is_Empty then Lines.First_Index else Result);
   end Line_Of;

   procedure Run
     (Lines  : Line_Vectors.Vector;
      Index  : Positive;
      Length : Natural;
      First  : out Natural;
      Last   : out Natural) is
   begin
      if Index > Lines.Last_Index then
         First := Length;
         Last := Length;
         return;
      end if;
      First := Natural'Min (Lines (Index).First, Length);
      Last := (if Index < Lines.Last_Index then Natural'Min (Lines (Index + 1).First, Length) else Length);
   end Run;

   function Extents
     (Lines       : Line_Vectors.Vector;
      First, Last : Natural;
      Whole       : A11y.Geometry.Rectangle)
      return A11y.Geometry.Rectangle
   is
      From : constant Natural := Line_Of (Lines, First);
      To   : constant Natural := (if Last > First then Line_Of (Lines, Last - 1) else From);
      Left, Top, Right, Bottom : A11y.Geometry.Coordinate;
   begin
      if From = 0 then
         return Whole;
      end if;
      Left := Lines (From).Bounds.Origin.X;
      Top := Lines (From).Bounds.Origin.Y;
      Right := Left + A11y.Geometry.Coordinate (Lines (From).Bounds.Extent.Width);
      Bottom := Top + A11y.Geometry.Coordinate (Lines (From).Bounds.Extent.Height);
      for Index in From + 1 .. To loop
         declare
            B : A11y.Geometry.Rectangle renames Lines (Index).Bounds;
         begin
            Left := A11y.Geometry.Coordinate'Min (Left, B.Origin.X);
            Top := A11y.Geometry.Coordinate'Min (Top, B.Origin.Y);
            Right := A11y.Geometry.Coordinate'Max (Right, B.Origin.X + A11y.Geometry.Coordinate (B.Extent.Width));
            Bottom := A11y.Geometry.Coordinate'Max (Bottom, B.Origin.Y + A11y.Geometry.Coordinate (B.Extent.Height));
         end;
      end loop;
      return (Origin => (X => Left, Y => Top),
              Extent => (Width => A11y.Geometry.Length (Right - Left), Height => A11y.Geometry.Length (Bottom - Top)));
   end Extents;

   function Offset_At (Lines : Line_Vectors.Vector; X, Y : A11y.Geometry.Coordinate) return Integer is
   begin
      for L of Lines loop
         if X >= L.Bounds.Origin.X and then X < L.Bounds.Origin.X + A11y.Geometry.Coordinate (L.Bounds.Extent.Width)
           and then Y >= L.Bounds.Origin.Y
           and then Y < L.Bounds.Origin.Y + A11y.Geometry.Coordinate (L.Bounds.Extent.Height)
         then
            return L.First;
         end if;
      end loop;
      return -1;
   end Offset_At;

end A11y.Text_Lines;
