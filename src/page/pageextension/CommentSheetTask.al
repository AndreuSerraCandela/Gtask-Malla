pageextension 80011 "CommentSheetTask" extends "Comment Sheet"
{
    layout
    {
        addafter(Comment)
        {
            field("Fecha Cobro/Proxima Gestión"; Rec."Fecha Cobro/Proxima Gestión")
            {
                ApplicationArea = All;
                ToolTip = 'Al indicar la fecha se crea una tarea de la categoría RECORDATORIO para ese día.';
                Visible =
                    (Rec."Table Name" = Rec."Table Name"::Customer) or
                    ((Rec."Table Name" = Rec."Table Name"::Anotaciones) and not Rec.Proveedor);
            }
        }
    }

    actions
    {
        addlast(Processing)
        {
            action(ActualizarTareaRecordatorio)
            {
                ApplicationArea = All;
                Caption = 'Crear/actualizar tarea recordatorio';
                Image = Refresh;
                ToolTip = 'Crea la tarea pendiente o actualiza sus datos, fecha y vínculo con el cliente.';
                Visible =
                    (Rec."Table Name" = Rec."Table Name"::Customer) or
                    ((Rec."Table Name" = Rec."Table Name"::Anotaciones) and not Rec.Proveedor);

                trigger OnAction()
                begin
                    Rec.TestField("Fecha Cobro/Proxima Gestión");
                    Rec.CrearOActualizarRecordatorio();
                    Rec.Modify(true);
                    CurrPage.Update(false);
                    Message('Tarea de recordatorio creada o actualizada.');
                end;
            }
        }
    }
}
