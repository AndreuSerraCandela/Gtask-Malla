page 50127 "Detalle Log Parada"
{
    ApplicationArea = All;
    Caption = 'Detalle log parada';
    PageType = List;
    SourceTable = "User Task";
    SourceTableTemporary = true;
    Editable = false;
    InsertAllowed = false;
    DeleteAllowed = false;
    ModifyAllowed = false;
    UsageCategory = None;

    layout
    {
        area(Content)
        {
            repeater(Lineas)
            {
                field(Tipo; TipoEntradaTxt())
                {
                    ApplicationArea = All;
                    Caption = 'Tipo';
                    ToolTip = 'Cambio de ficha, incidencia, orden de trabajo o tarea.';
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        AbrirOrigen();
                    end;
                }
                field("Start DateTime"; Rec."Start DateTime")
                {
                    ApplicationArea = All;
                    Caption = 'Fecha';
                    ToolTip = 'Fecha de la incidencia o tarea.';
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        AbrirOrigen();
                    end;
                }
                field("Due DateTime"; Rec."Due DateTime")
                {
                    ApplicationArea = All;
                    Caption = 'Fecha vencimiento';
                    ToolTip = 'Fecha de vencimiento o actuación prevista.';
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        AbrirOrigen();
                    end;
                }
                field(Estado; Rec.Estado)
                {
                    ApplicationArea = All;
                    Caption = 'Estado';
                    ToolTip = 'Estado de la incidencia o tarea.';
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        AbrirOrigen();
                    end;
                }
                field(Title; Rec.Title)
                {
                    ApplicationArea = All;
                    Caption = 'Referencia';
                    ToolTip = 'Número o título de referencia.';
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        AbrirOrigen();
                    end;
                }
                field(Descripcion; Rec.GetDescription())
                {
                    ApplicationArea = All;
                    Caption = 'Descripción';
                    ToolTip = 'Descripción ampliada.';
                    MultiLine = true;
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        AbrirOrigen();
                    end;
                }
                field(Usuario; NombreUsuarioTxt())
                {
                    ApplicationArea = All;
                    Caption = 'Usuario';
                    ToolTip = 'Usuario asignado o creador.';
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        AbrirOrigen();
                    end;
                }
                field(Adjuntos; TieneAdjuntosTxt)
                {
                    ApplicationArea = All;
                    Caption = 'Adjuntos';
                    ToolTip = 'Indica si la incidencia tiene imágenes asociadas o la tarea tiene documentos adjuntos. Abra el registro para ver o subir documentación.';
                    Editable = false;
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        AbrirOrigen();
                    end;
                }
            }
        }
    }


    actions
    {
        area(Processing)
        {
            action(AbrirRegistro)
            {
                ApplicationArea = All;
                Caption = 'Abrir';
                Image = View;
                ToolTip = 'Abre el cambio de ficha o la tarea asociada.';

                trigger OnAction()
                begin
                    AbrirOrigen();
                end;
            }
            action(Refresh)
            {
                ApplicationArea = All;
                Caption = 'Actualizar';
                Image = Refresh;
                ToolTip = 'Vuelve a cargar los cambios de ficha y las tareas de la parada.';

                trigger OnAction()
                var
                    Procesos_GTask: Codeunit Procesos_GTask;
                begin
                    Procesos_GTask.CargarLineas(Rec, EmplazamientoParada);
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                actionref(AbrirRegistro_Promoted; AbrirRegistro) { }
                actionref(Refresh_Promoted; Refresh) { }
            }
        }
    }

    trigger OnAfterGetRecord()
    var
        Procesos_GTask: Codeunit Procesos_GTask;
    begin
        if Procesos_GTask.LineaLogTieneAdjuntos(Rec) then
            TieneAdjuntosTxt := 'Sí'
        else
            TieneAdjuntosTxt := 'No';
    end;

    procedure SetEmplazamiento(Emplazamiento: Record Emplazamientos)
    begin
        EmplazamientoParada := Emplazamiento;
        EmplazamientoCargado := Emplazamiento."Nº Emplazamiento" <> '';
    end;

    trigger OnOpenPage()
    var
        Procesos_GTask: Codeunit Procesos_GTask;
    begin
        if not EmplazamientoCargado then
            Error('No se ha indicado la parada. Use la acción Detalle log parada en Paradas Bus o en la ficha de la parada.');
        Procesos_GTask.CargarLineas(Rec, EmplazamientoParada);
    end;

    local procedure AbrirOrigen()
    var
        Procesos_GTask: Codeunit Procesos_GTask;
    begin
        Procesos_GTask.AbrirRegistroOrigen(Rec);
    end;

    local procedure TipoEntradaTxt(): Text[30]
    begin
        case Rec.Resource of
            'CAMBIO':
                exit('Cambio ficha');
            'INCIDENCIA':
                exit('Incidencia');
            'ORDEN':
                exit('Orden trabajo');
            'TAREA':
                exit('Tarea');
            else
                if Rec.Id_record.TableNo = Database::Incidencias then
                    exit('Incidencia')
                else
                    exit('Tarea');
        end;
    end;

    local procedure NombreUsuarioTxt(): Text[100]
    var
        UsuarioGtask: Record UsuariosGtask;
        User: Record User;
    begin
        if IsNullGuid(Rec."Assigned To") then
            exit('');
        UsuarioGtask.SetRange("Id Usuario", Rec."Assigned To");
        if UsuarioGtask.FindFirst() then
            exit(CopyStr(UsuarioGtask.Nombre + ' ' + UsuarioGtask.Apellido, 1, 100));
        User.SetRange("User Security ID", Rec."Assigned To");
        if User.FindFirst() then begin
            if User."Full Name" <> '' then
                exit(CopyStr(User."Full Name", 1, 100));
            exit(CopyStr(User."User Name", 1, 100));
        end;
        exit('');
    end;

    var
        EmplazamientoParada: Record Emplazamientos;
        EmplazamientoCargado: Boolean;
        TieneAdjuntosTxt: Text[3];
}
