with A11y.Node_Ids;

--  What a screen reader asked the application to do: activate an object
--  (Action.DoAction), move the focus to it (Component.GrabFocus), or select
--  it (Selection.SelectChild on its container). The
--  D-Bus side records a request it has accepted; the application takes the
--  requests from its event loop and carries them out, since only it can.
package A11y.Linux.ATSPi_Requests is

   type Request_Kind is (Activate, Focus, Select_Item, Set_Caret, Select_Text);

   type Request is record
      Kind : Request_Kind := Activate;
      Node : A11y.Node_Ids.Node_Id := A11y.Node_Ids.No_Node;
      --  The caret's new offset (Set_Caret, as First), or the run to select
      --  [First, Last) (Select_Text; empty clears the selection).
      First : Natural := 0;
      Last  : Natural := 0;
   end record;

   --  Record an accepted request; the oldest are kept when the queue is full.
   procedure Push (Item : Request);

   --  The oldest request not yet taken, if any.
   function Pop (Item : out Request) return Boolean;

end A11y.Linux.ATSPi_Requests;
