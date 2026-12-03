pageextension 92157 "UserTaskList" extends "User Task List"
{
    layout
    {
        modify("Start DateTime")
        {
            Visible = true;
        }
        addafter("Due DateTime")
        {
            field("Fecha finalización"; Rec."Completed DateTime")
            {
                ApplicationArea = All;
                Caption = 'Fecha finalización';
                Editable = false;
                StyleExpr = EstadoStyle;
                ToolTip = 'Fecha real de cierre de la tarea (campo estándar Completed DateTime de Business Central).';
            }
        }
        addafter("Title")
        {
            field(Description; Rec.GetDescription())
            {
                ApplicationArea = All;
                StyleExpr = EstadoStyle;
            }
        }

        modify("Assigned To User Name")
        {
            Visible = false;
        }
        addbefore("created by User Name")
        {
            field(Responsable; Rec."Assigned To User Name")
            {
                Caption = 'Responsable';
                ApplicationArea = Basic, Suite;
                StyleExpr = EstadoStyle;
                DrillDown = false;
                ToolTip = 'Responsable de la tarea';

                trigger OnAssistEdit()
                var
                    User: Record UsuariosGtask;
                    Users: Page UsuariosGtask;
                begin
                    User.SetRange("Id Usuario", Rec."Assigned To");
                    if User.FindFirst() then begin
                        User.SetRange("Id Usuario");
                        User.Get(User."Id Gtask");
                        Users.SetRecord(User);
                    end;

                    Users.LookupMode := true;
                    if Users.RunModal() = ACTION::LookupOK then begin
                        Users.GetRecord(User);
                        Rec.Validate("Assigned To", User."Id Usuario");
                        CurrPage.Update(true);
                    end;
                end;

            }
            field(Supervisor; Rec."Supervisor User Name")
            {
                Caption = 'Supervisor';
                ApplicationArea = Basic, Suite;
                StyleExpr = EstadoStyle;
                DrillDown = false;
                ToolTip = 'Especifique el supervisor de la tarea';

                trigger OnAssistEdit()
                var
                    User: Record UsuariosGtask;
                    Users: Page UsuariosGtask;
                begin
                    User.SetRange("Id Usuario", Rec.Supervisor);
                    if User.FindFirst() then begin
                        User.SetRange("Id Usuario");
                        User.Get(User."Id Gtask");
                        Users.SetRecord(User);
                    end;
                    Users.LookupMode := true;
                    if Users.RunModal() = ACTION::LookupOK then begin
                        Users.GetRecord(User);
                        Rec.Supervisor := User."Id Usuario";
                        CurrPage.Update(true);
                    end;
                end;

            }
            field(Departamento; Rec.Departamento)
            {
                ApplicationArea = All;
                StyleExpr = EstadoStyle;
            }
            field(Servicio; Rec.Servicio)
            {
                ApplicationArea = All;
                StyleExpr = EstadoStyle;
            }
        }
        modify("User Task Group Assigned To")
        {
            Caption = 'Categoría';
            StyleExpr = EstadoStyle;
        }
        addafter("User Task Group Assigned To")
        {
            field(Job; Rec."Job No.")
            {
                Caption = 'Nº Proyecto';
                ApplicationArea = All;
                StyleExpr = EstadoStyle;
            }
            field(Estado; Rec.Estado)
            {
                Caption = 'Estado';
                ApplicationArea = All;
                StyleExpr = EstadoStyle;
            }
            field(Zona; ZonaTarea())
            {
                Caption = 'Zona';
                ApplicationArea = All;
                StyleExpr = EstadoStyle;
            }
        }

    }
    actions
    {
        addafter("Delete User Tasks")
        {
            //hABILITAR pARA CREAR PARTE DE TRABAJO
            action(CreateParte)
            {
                ApplicationArea = All;
                Caption = 'Permitir Parte de Trabajo';
                Image = Create;
                trigger OnAction()
                begin
                    Rec.CrearParte := true;
                    Rec.Modify();
                end;
            }
            action("Crear Tarea GTask")
            {
                ApplicationArea = All;
                Caption = 'Crear Tarea GTask';
                Image = SendTo;

                trigger OnAction()
                var
                    UserTask: Record "User Task";
                    Gtask: Codeunit GTask;
                    Creadas: Integer;
                    Omitidas: Integer;
                begin
                    CurrPage.SetSelectionFilter(UserTask);
                    if UserTask.FindSet() then
                        repeat
                            if UserTask.Id_Tarea = '' then begin
                                Gtask.CrearTareaTecnico(Rec.Resource, UserTask, UserTask.Departamento, UserTask.Servicio, false);
                                Creadas += 1;
                            end else
                                Omitidas += 1;
                        until UserTask.Next() = 0;

                    CurrPage.Update(false);
                    Message('Tareas creadas en GTask: %1. Tareas omitidas por tener Id_Tarea: %2.', Creadas, Omitidas);
                end;
            }

            action("Avanzar Nueva Tarea")
            {
                ApplicationArea = All;
                Caption = 'Avanzar Nueva Tarea';
                Image = Task;
                trigger OnAction()
                var
                    Categoria: Record "User Task Group";
                    Departamento: Record "Responsibility Center";
                    Gtask: Codeunit GTask;
                    UserxCategoria: Record "User Task Group Member";
                    dpto: Text;
                begin
                    Message('Elija la categoría de la nueva tarea');
                    If Page.RunModal(Page::"User Task Groups", Categoria) <> Action::LookupOK then
                        exit;
                    UserxCategoria.SetRange("User Task Group Code", Categoria.Code);
                    dpto := '';
                    if UserxCategoria.FindFirst() then begin
                        dpto := UserxCategoria.Departamento;
                        repeat
                            if UserxCategoria.Departamento <> dpto then begin
                                dpto := '';
                                break;
                            end;
                        until UserxCategoria.Next() = 0;
                    end;
                    if dpto = '' then begin
                        Message('Elija el departamento de la nueva tarea, quien debe hacer el trabajo');
                        if Page.RunModal(Page::"Responsibility Center list", Departamento) <> Action::LookupOK then
                            exit;
                        dpto := Departamento.Code;

                    end;
                    if dpto <> '' then
                        Gtask.DupliCarTarea(Rec.GetDescription(), dpto, Rec.Servicio, Rec.Title, Categoria.Code, false, '', '', Rec);
                    If Confirm('Quiere finalizar la tarea actual?') then begin
                        Rec.Validate(Estado, Rec.Estado::Finalizado);
                        Rec.Modify();
                    end;
                end;
            }
            action("Tareas Supervisadas")
            {
                ApplicationArea = All;
                Caption = 'Tareas Supervisadas';
                Image = ServiceTasks;
                trigger OnAction()
                var
                begin
                    rec.SetRange("Assigned To");
                    Rec.SetRange("Supervisor", UserSecurityId());
                end;
            }
            action("Tareas Asignadas")
            {
                ApplicationArea = All;
                Caption = 'Tareas Asignadas';
                Image = Task;
                trigger OnAction()
                var
                begin
                    rec.SetRange(Supervisor);
                    rec.SetRange("Assigned To", UserSecurityId());
                end;
            }
            action("Tareas creadas")
            {
                ApplicationArea = All;
                Caption = 'Tareas creadas';
                Image = TaskPage;
                trigger OnAction()
                var
                begin
                    Rec.SetRange("Assigned To");
                    Rec.SetRange(Supervisor);
                    rec.SetRange("created by", UserSecurityId());
                end;
            }
            action("Actualizar Proyectos")
            {
                ApplicationArea = All;
                Caption = 'Actualizar Proyectos';
                Image = RefreshVoucher;
                trigger OnAction()
                var
                    OrdenFijacion: Record "Cab Orden fijación";
                    DocAttach: Record "Document Attachment";
                    DocAttachNew: Record "Document Attachment";
                    Task: Record "User Task";
                    a: Integer;
                begin
                    DocAttach.SetRange("Table ID", Database::"User Task");
                    If DocAttach.FindSet() then
                        repeat
                            Task.SetRange("No.", DocAttach."No.");
                            If Task.FindFirst() then begin
                                If OrdenFijacion.Get(Task.OrdenFijacion) then begin
                                    DocAttachNew.SetRange("Table ID", Database::Job);
                                    DocAttachNew.SetRange(Id, DocAttach.Id);
                                    If Not DocAttachNew.FindFirst() then begin
                                        DocAttachnew := DocAttach;
                                        DocAttachNew."Table ID" := Database::Job;
                                        DocAttachNew."No." := OrdenFijacion."Nº Proyecto";
                                        repeat
                                            DocAttachNew."Line No." := a;
                                            a += 1;
                                        until DocAttachNew.Insert();
                                        a := 0;
                                    end;
                                end;
                            end;

                        until DocAttach.Next() = 0;
                end;
            }
            action("Recuperar IdQR")
            {
                ApplicationArea = all;
                Image = BarCode;
                trigger OnAction()
                var
                    Task: Record "User Task";
                    Gtask: Codeunit GTask;
                begin
                    CurrPage.SetSelectionFilter(Task);
                    If Task.FindSet() Then
                        repeat
                            If Task.IdQr = '' Then begin
                                Clear(Gtask);
                                Task.IdQr := Gtask.DevuelveDatoTarea(Task.Id_Tarea, 'IdQr');
                                Task.Modify();
                            end;
                        until Task.Next() = 0;
                end;
            }
            action("Finalizar Todas las Tareas")
            {
                ApplicationArea = All;
                Caption = 'Finalizar Todas las Tareas de Limpieza';
                Image = ClosePeriod;
                trigger OnAction()
                var
                    UserTask: Record "User Task";
                begin
                    CurrPage.SetSelectionFilter(UserTask);
                    UserTask.SetRange("User Task Group Assigned To", 'LIMPIEZA');
                    if UserTask.FindSet() then
                        repeat
                            UserTask.Validate(Estado, UserTask.Estado::Finalizado);
                            UserTask.Modify();
                        until UserTask.Next() = 0;
                end;
            }
            // action("Actualizar Documentos Adjuntos")
            // {
            //     ApplicationArea = All;
            //     Caption = 'Actualizar Documentos Adjuntos';
            //     Image = RefreshVoucher;
            //     trigger OnAction()
            //     var
            //         UserTask: Record "User Task";
            //         DocumentAttachment: Record "Document Attachment";
            //         DocumentAttachment2: Record "Document Attachment";
            //     begin
            //         CurrPage.SetSelectionFilter(UserTask);

            //         if UserTask.FindSet() then
            //             repeat
            //                 DocumentAttachment.SetRange("Table ID", Database::"User Task");
            //                 DocumentAttachment.SetRange("No.", UserTask."No.");
            //                 if DocumentAttachment.FindSet() then
            //                     repeat
            //                         DocumentAttachment2.SetRange("Table ID", Database::"User Task");
            //                         DocumentAttachment2.SetRange("No.", UserTask."No.");
            //                         DocumentAttachment2.SetRange("File Name", DocumentAttachment."File Name");
            //                         DocumentAttachment2.SetFilter("URL", '<>%1', DocumentAttachment.Url);
            //                         if DocumentAttachment2.FindFirst() then begin
            //                             DocumentAttachment2.Delete(true);
            //                         end;
            //                     until DocumentAttachment.Next() = 0;
            //             until UserTask.Next() = 0;
            //     end;
            // }
            group(Emplazamiento)
            {
                Caption = 'Crear Tareas Emplazamientos';
                action("Crear Tarea Emplazamiento")
                {
                    ApplicationArea = All;
                    Image = ViewJob;
                    Visible = Emplazamiento;
                    trigger OnAction()
                    var
                        Gtask: Codeunit GTask;
                        UsuariodGtask: Record UsuariosGtask;
                        Supervisor: Guid;
                        Responsable: Guid;
                        RecRef: RecordRef;
                        Emplazamientos: Record Emplazamientos;
                        Categoria: code[20];
                    begin
                        Gtask.CrearCategorias(CompanyName);
                        Commit();
                        Emplazamientos.Get(EmplazaMintoId);
                        RecRef.GetTable(Emplazamientos);
                        UsuariodGtask.ChangeCompany('Malla Publicidad');
                        UsuariodGtask.SetRange(Departamento, 'TECNICO');
                        UsuariodGtask.SetRange(Supervisor, true);
                        if UsuariodGtask.FindFirst() then
                            Supervisor := UsuariodGtask."Id Usuario";
                        if not IsNullGuid(Supervisor) then begin
                            UsuariodGtask.SetRange(Supervisor);
                            UsuariodGtask.SetFilter("Id Usuario", '<>%1', Supervisor);
                            if UsuariodGtask.FindFirst() then
                                Responsable := UsuariodGtask."Id Usuario";
                        end;
                        if IsNullGuid(Responsable) then
                            Responsable := Supervisor;

                        Gtask.CrearTareaEmpazamiento(RecRef, Emplazamientos."Nº Emplazamiento" + ' ' + Emplazamientos."Descripción"
                        , Responsable, Supervisor, 'TECNICO', 'TECNICO', false, '', Categoria);


                    end;
                }
                //Crear Tarea Pago Emplazamiento
                action("Crear Tarea Pago Emplazamiento")
                {
                    ApplicationArea = All;
                    Image = ViewJob;
                    Visible = Emplazamiento;
                    trigger OnAction()
                    var
                        Gtask: Codeunit GTask;
                        UsuariodGtask: Record UsuariosGtask;
                        Supervisor: Guid;
                        Responsable: Guid;
                        RecRef: RecordRef;
                        Emplazamientos: Record Emplazamientos;
                    begin
                        Gtask.CrearCategorias(CompanyName);
                        Commit();
                        Emplazamientos.Get(EmplazaMintoId);
                        RecRef.GetTable(Emplazamientos);
                        UsuariodGtask.ChangeCompany('Malla Publicidad');
                        UsuariodGtask.SetRange(Departamento, 'TECNICO');
                        UsuariodGtask.SetRange(Supervisor, true);
                        if UsuariodGtask.FindFirst() then
                            Supervisor := UsuariodGtask."Id Usuario";
                        if not IsNullGuid(Supervisor) then begin
                            UsuariodGtask.SetRange(Supervisor);
                            UsuariodGtask.SetFilter("Id Usuario", '<>%1', Supervisor);
                            if UsuariodGtask.FindFirst() then
                                Responsable := UsuariodGtask."Id Usuario";
                        end;
                        if IsNullGuid(Responsable) then
                            Responsable := Supervisor;

                        Gtask.CrearTareaEmpazamiento(RecRef, Emplazamientos."Nº Emplazamiento" + ' ' + Emplazamientos."Descripción"
                        , Responsable, Supervisor, 'TECNICO', 'TECNICO', false, '', 'PAGOS EMPLAZAMIENTOS');


                    end;
                }
                action("Crear Tarea ASUME")
                {
                    ApplicationArea = All;
                    Image = ViewJob;
                    Visible = Emplazamiento;
                    trigger OnAction()
                    var
                        Gtask: Codeunit GTask;
                        UsuariodGtask: Record UsuariosGtask;
                        Supervisor: Guid;
                        Responsable: Guid;
                        RecRef: RecordRef;
                        Emplazamientos: Record Emplazamientos;
                    begin
                        Gtask.CrearCategorias(CompanyName);
                        Commit();
                        Emplazamientos.Get(EmplazaMintoId);
                        RecRef.GetTable(Emplazamientos);
                        UsuariodGtask.ChangeCompany('Malla Publicidad');
                        UsuariodGtask.SetRange(Departamento, 'TECNICO');
                        UsuariodGtask.SetRange(Supervisor, true);
                        if UsuariodGtask.FindFirst() then
                            Supervisor := UsuariodGtask."Id Usuario";
                        if not IsNullGuid(Supervisor) then begin
                            UsuariodGtask.SetRange(Supervisor);
                            UsuariodGtask.SetFilter("Id Usuario", '<>%1', Supervisor);
                            if UsuariodGtask.FindFirst() then
                                Responsable := UsuariodGtask."Id Usuario";
                        end;
                        if IsNullGuid(Responsable) then
                            Responsable := Supervisor;

                        Gtask.CrearTareaEmpazamiento(RecRef, Emplazamientos."Nº Emplazamiento" + ' ' + Emplazamientos."Descripción"
                        , Responsable, Supervisor, 'TECNICO', 'TECNICO', false, '', 'ASUMES');


                    end;
                }
            }
        }
        addbefore("User Task Groups_Promoted")
        {
            actionref("Avanzar_Nueva_Tarea_ref"; "Avanzar Nueva Tarea") { }
            actionref("Tareas_Supervisadas_ref"; "Tareas Supervisadas") { }
            actionref("Tareas_Asignadas_ref"; "Tareas Asignadas") { }
            actionref("Tareas_Creadas_ref"; "Tareas creadas") { }
            actionref(CreateParte_Ref; CreateParte) { }
            group(Emplazamientos)
            {
                Caption = 'Crear Tareas Emplazamientos';
                actionref("Crear Tarea Emplazamiento_ref"; "Crear Tarea Emplazamiento") { }
                actionref("Crear Tarea Pago Emplazamiento_ref"; "Crear Tarea Pago Emplazamiento") { }
                actionref("Crear Tarea ASUME_ref"; "Crear Tarea ASUME") { }
            }
        }
    }
    trigger OnOpenPage()
    begin
        // Rec.SetRange("Assigned To", UserSecurityId());
    end;

    var
        EstadoStyle: Text;
        Emplazamiento: Boolean;
        EmplazaMintoId: RecordId;

    trigger OnAfterGetRecord()
    begin
        case Rec.Estado of
            Rec.Estado::Pendiente:
                EstadoStyle := 'Attention';
            Rec.Estado::"En Proceso":
                EstadoStyle := 'StrongAccent';
            Rec.Estado::Finalizado:
                EstadoStyle := 'Favorable';
            Rec.Estado::Cancelado:
                EstadoStyle := 'Unfavorable';
        end;
    end;

    procedure SetEmplazamiento(EmplazamientoId: RecordId)
    begin
        Emplazamiento := true;
        EmplazaMintoId := EmplazamientoId;
        Rec.SetRange(Id_Record, EmplazamientoId);
    end;

    local procedure ZonaTarea(): Text
    var
        ParadaBus: Record Emplazamientos;
        Resource: Record Resource;
    begin
        Case Rec."User Task Group Assigned To" of
            'LIMPIEZA':
                begin
                    If ParadaBus.Get(Rec.Id_record) then
                        exit(TextoZona(ParadaBus."Zona Limpieza"))
                    else
                        exit('');
                end;
            'REVISION':
                begin
                    If ParadaBus.Get(Rec.Id_record) then
                        exit(TextoZona(ParadaBus."Zona Limpieza"))
                    else
                        exit('');
                end;

            'MTO', 'EMT':
                begin
                    if Rec.Id_record.TableNo = Database::Resource Then begin
                        If Resource.Get(Rec.Id_record) then
                            exit(TextoZona(Resource."Zona Mantenimiento"))
                        else
                            exit('');
                    end;
                    if Rec.Id_record.TableNo = Database::Emplazamientos Then begin
                        If ParadaBus.Get(Rec.Id_record) then
                            exit(TextoZona(ParadaBus."Zona Mantenimiento"))
                        else
                            exit('');
                    end;
                end;

        end;
    end;

    procedure TextoZona(Zona: Integer): Text
    var
        ZonasLimpieza: Record "Zonas Limpieza";
    begin
        If ZonasLimpieza.Get(Zona) then
            exit(ZonasLimpieza."Descripción")
        else
            exit('');
    end;

}
