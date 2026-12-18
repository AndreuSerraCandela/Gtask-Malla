
/// <summary>
/// Codeunit GTask (ID 80110).
/// </summary>
codeunit 7001149 Procesos_GTask
{
    var
        Qwark: Option Ocr,Qwark;
        LToken: Text;
        Gtask: Codeunit Gtask;

    trigger OnRun()
    begin
        CrearTareasLimpiezaTodasParadasSemana();
        Gtask.CrearTareasSinId();
    end;

    #region eventos
    [EventSubscriber(ObjectType::Table, Database::"Time Sheet Header", 'OnValidateResourceNoOnBeforeTestFields', '', false, false)]
    local procedure OnValidateResourceNoOnBeforeTestFields(Resource: Record Resource; var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Time Sheet Line", 'OnBeforeSetApproverIDFromResource', '', false, false)]
    local procedure OnBeforeSetApproverIDFromResource(Resource: Record Resource; var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task", 'OnAfterInsertEvent', '', false, false)]
    local procedure UserTaskOnAfterInsert(var Rec: Record "User Task"; RunTrigger: Boolean)
    begin
        if not RunTrigger then
            exit;
        ActualizarGrupoTarea(Rec, true);
    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task", 'OnAfterValidateEvent', 'Assigned To', false, false)]
    local procedure OnAfterValidateAssignedTo(var Rec: Record "User Task"; var xRec: Record "User Task"; CurrFieldNo: Integer)
    begin
        ActualizarGrupoTarea(Rec, false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task", 'OnAfterValidateEvent', 'Categoría', false, false)]
    local procedure OnAfterValidateCategoria(var Rec: Record "User Task"; var xRec: Record "User Task"; CurrFieldNo: Integer)
    begin
        ActualizarGrupoTarea(Rec, false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task", 'OnAfterValidateEvent', 'User Task Group Assigned To', false, false)]
    local procedure OnAfterValidateUserTaskGroup(var Rec: Record "User Task"; var xRec: Record "User Task"; CurrFieldNo: Integer)
    begin
        ActualizarGrupoTarea(Rec, false);
    end;

    [EventSubscriber(ObjectType::Table, Database::Solicitudes, 'OnAfterValidateEvent', 'Presentación', false, false)]
    local procedure SolicitudesOnAfterValidatePresentacion(var Rec: Record Solicitudes; var xRec: Record Solicitudes; CurrFieldNo: Integer)
    begin
        if Rec.Presentación = 0D then
            exit;
        if xRec.Presentación <> 0D then
            exit;
        EncolarTareaSolicitud(Rec, 'Solicitud Presentada', Rec.Presentación);
    end;

    [EventSubscriber(ObjectType::Table, Database::Solicitudes, 'OnAfterValidateEvent', 'Fecha Tasas Recibidas', false, false)]
    local procedure SolicitudesOnAfterValidateFechaTasasRecibidas(var Rec: Record Solicitudes; var xRec: Record Solicitudes; CurrFieldNo: Integer)
    begin
        if Rec."Fecha Tasas Recibidas" = 0D then
            exit;
        if xRec."Fecha Tasas Recibidas" <> 0D then
            exit;
        EncolarTareaSolicitud(Rec, 'Solicitud Tasas Recibidas', Rec."Fecha Tasas Recibidas");
    end;

    [EventSubscriber(ObjectType::Table, Database::Solicitudes, 'OnAfterValidateEvent', 'Fecha Tasas Pagadas', false, false)]
    local procedure SolicitudesOnAfterValidateFechaTasasPagadas(var Rec: Record Solicitudes; var xRec: Record Solicitudes; CurrFieldNo: Integer)
    begin
        if Rec."Fecha Tasas Pagadas" = 0D then
            exit;
        if xRec."Fecha Tasas Pagadas" <> 0D then
            exit;
        EncolarTareaSolicitud(Rec, 'Solicitud Tasas Pagadas', Rec."Fecha Tasas Pagadas");
    end;

    procedure EncolarTareaSolicitud(var Solicitud: Record Solicitudes; Motivo: Text; FechaReferencia: Date)
    var
        Cola: Record "Cola Tarea Solicitud";
    begin
        Cola.Init();
        Cola."Nº Solicitud" := Solicitud."Nº Solicitud";
        Cola.Motivo := CopyStr(Motivo, 1, MaxStrLen(Cola.Motivo));
        Cola."Fecha Referencia" := FechaReferencia;
        Cola.Insert(true);
        if not TaskScheduler.CanCreateTask() then
            exit;
        TaskScheduler.CreateTask(
            Codeunit::"Procesar Cola Tarea Solicitud",
            0,
            true,
            CompanyName,
            CurrentDateTime,
            Cola.RecordId);
    end;

    /// <summary>
    /// Crea/actualiza la tarea GTask de una solicitud y envía el correo, sin preguntas ni páginas.
    /// Si ya existe tarea: cambia el Title y envía correo. Si no: crea tarea + GTask + correo.
    /// </summary>
    procedure CrearTareaSolicitudSilenciosa(var Solicitud: Record Solicitudes; Motivo: Text; FechaReferencia: Date)
    var
        GtaskLocal: Codeunit GTask;
        UserTask: Record "User Task";
        User: Record User;
        DoccAttach: Record "Document Attachment";
        DoccAttach2: Record "Document Attachment";
        EmailResponsable: Text[250];
        EmailSupervisor: Text[250];
        Responsable: Guid;
        Supervisor: Guid;
        ListaCorreos: Text;
        Asunto: Text;
        Titulo: Text[250];
        Referencia: Text;
    begin
        if not User.Get(UserSecurityId()) then
            exit;
        if Motivo = '' then
            Motivo := 'Solicitud';
        if FechaReferencia = 0D then
            FechaReferencia := WorkDate();

        Referencia := Solicitud."Nº Autorización";
        if Referencia = '' then
            Referencia := Solicitud."Nº Expediente";
        if Referencia = '' then
            Referencia := Solicitud."Nº Recurso";
        Titulo := CopyStr(Motivo + ': ' + Referencia, 1, MaxStrLen(Titulo));
        Asunto := CopyStr(Motivo + ' ' + Referencia, 1, MaxStrLen(Asunto));

        UserTask.SetRange(Id_record, Solicitud.RecordId);
        if UserTask.FindFirst() then begin
            UserTask.Validate(Title, Titulo);
            UserTask.Modify(true);
            Email(UserTask, EmailResponsable, EmailSupervisor);
            EnviaCorreo(
                UserTask."No.", TextoCorreoSolicitud(Solicitud, UserTask, Titulo), true, '', false,
                Asunto, EmailResponsable, EmailSupervisor, ListaCorreos, '',
                User."Full Name", false, UserTask.Id_Tarea, false, true);
            exit;
        end;

        GtaskLocal.CrearCategorias(CompanyName);

        UserTask.Init();
        UserTask.Validate(Title, Titulo);
        UserTask.SetDescription(Solicitud.GetWorkDescription());
        UserTask."Created By" := UserSecurityId();
        UserTask.Validate("Created DateTime", CurrentDateTime);
        if Date2DWY(FechaReferencia, 1) = 5 then begin
            UserTask."Start DateTime" := CreateDateTime(FechaReferencia, 080000T);
            UserTask."Due DateTime" := CreateDateTime(CalcDate('3D', FechaReferencia), 130000T);
        end else begin
            UserTask."Start DateTime" := CreateDateTime(FechaReferencia, 080000T);
            UserTask."Due DateTime" := CreateDateTime(CalcDate('1D', FechaReferencia), 130000T);
        end;

        DevuelveSupervisoryResponsable(
            Responsable, Supervisor, 'JURIDICO', 'JURIDICO', 'Solicitud',
            EmailResponsable, EmailSupervisor, User, UserTask, ListaCorreos);

        UserTask.Validate(Priority, UserTask.Priority::High);
        UserTask.Validate("Object Type", UserTask."Object Type"::Page);
        UserTask.Validate("Object ID", Page::"Ficha Solicitudes");
        UserTask.Id_record := Solicitud.RecordId;
        UserTask.Insert(true);
        UserTask."No." := Format(UserTask.ID);
        UserTask.Modify();

        if IsNullGuid(UserTask.Supervisor) or IsNullGuid(UserTask."Assigned To")
            or (UserTask."User Task Group Assigned To" = '')
            or (UserTask.Departamento = '')
            or (UserTask.Servicio = '')
        then begin
            UserTask.Delete();
            exit;
        end;

        // Misma fuente de adjuntos que la acción "Crear Tarea" de Ficha Solicitudes.
        DoccAttach.SetRange("Table ID", Database::Reclamaciones);
        DoccAttach.SetRange("Line No.", Solicitud."Nº Solicitud");
        if DoccAttach.FindSet() then
            repeat
                DoccAttach2 := DoccAttach;
                DoccAttach2."Table ID" := Database::"User Task";
                DoccAttach2."No." := UserTask."No.";
                DoccAttach2."Line No." := 0;
                if DoccAttach2.Insert() then;
            until DoccAttach.Next() = 0;

        Clear(GtaskLocal);
        GtaskLocal.CrearTareaTecnico('', UserTask, UserTask.Departamento, UserTask.Servicio, false);
        UserTask.Get(UserTask.ID);
        Email(UserTask, EmailResponsable, EmailSupervisor);

        EnviaCorreo(
            UserTask."No.", TextoCorreoSolicitud(Solicitud, UserTask, Titulo), true, '', false,
            Asunto, EmailResponsable, EmailSupervisor, ListaCorreos, '',
            User."Full Name", false, UserTask.Id_Tarea, false, true);
    end;

    local procedure TextoCorreoSolicitud(var Solicitud: Record Solicitudes; var UserTask: Record "User Task"; Titulo: Text): Text
    var
        Emplazamientos: Record Emplazamientos;
        Resource: Record Resource;
        GtaskLocal: Codeunit GTask;
        Texto: Text;
        Descripcion: Text;
        Link: Text;
    begin
        Texto := Titulo;
        if Solicitud."Nº Expediente" <> '' then
            Texto += '<br>Nº expediente: ' + Solicitud."Nº Expediente";
        if Solicitud."Nº Autorización" <> '' then
            Texto += '<br>Nº autorización: ' + Solicitud."Nº Autorización";
        Descripcion := Solicitud.GetWorkDescription();
        if Descripcion = '' then
            Descripcion := Solicitud.Observaciones;
        if Descripcion = '' then Descripcion := UserTask.GetDescription();
        if Descripcion = '' then Descripcion := UserTask.Title;
        if Descripcion <> '' then
            Texto += '<br>Descripción: ' + Descripcion;
        if Resource.Get(Solicitud."Nº Recurso") then
            Texto += '<br>Recurso: ' + Resource."No." + ' ' + Resource.Name
        else
            if Solicitud."Nº Recurso" <> '' then
                Texto += '<br>Recurso: ' + Solicitud."Nº Recurso";
        if Emplazamientos.Get(Solicitud.Emplazamiento) then
            Texto += '<br>Emplazamiento: ' + Emplazamientos."Nº Emplazamiento" + ' ' + Emplazamientos."Descripción"
        else
            if Solicitud.Emplazamiento <> '' then
                Texto += '<br>Emplazamiento: ' + Solicitud.Emplazamiento;
        if Solicitud."Ubicación" <> '' then
            Texto += '<br>Ubicación: ' + Solicitud."Ubicación";
        if UserTask.ID <> 0 then begin
            Link := GetUrl(ClientType::Web, CompanyName, ObjectType::Page, Page::"User Task Card", UserTask);
            Link := GtaskLocal.UrlCorrecta(Link);
            Texto += '<br><a href="' + Link + '">Abrir la tarea ' + Format(UserTask.ID) + '</a>';
        end;
        exit(Texto);
    end;

    procedure ActualizarGrupoTarea(var Rec: Record "User Task"; Persistir: Boolean): Boolean
    var
        GrupoUsuario: Code[20];
        GrupoAnterior: Code[20];
    begin
        GrupoAnterior := Rec.Grupo;
        Clear(Rec.Grupo);

        if not IsNullGuid(Rec."Assigned To") then
            if BuscarGrupoUsuarioGtask(Rec."Assigned To", GrupoUsuario) then
                Rec.Grupo := GrupoUsuario;

        if Persistir and (Rec.Id <> 0) and (Rec.Grupo <> GrupoAnterior) then
            Rec.Modify(true);

        exit(Rec.Grupo <> GrupoAnterior);
    end;

    local procedure BuscarGrupoUsuarioGtask(UserId: Guid; var GrupoUsuario: Code[20]): Boolean
    var
        UsuarioGtask: Record UsuariosGtask;
    begin
        Clear(GrupoUsuario);
        if IsNullGuid(UserId) then
            exit(false);

        UsuarioGtask.SetRange("Id Usuario", UserId);
        if UsuarioGtask.FindFirst() then begin
            GrupoUsuario := UsuarioGtask.Grupo;
            if GrupoUsuario <> '' then
                exit(true);
        end;

        UsuarioGtask.Reset();
        UsuarioGtask.ChangeCompany('Malla Publicidad');
        UsuarioGtask.SetRange("Id Usuario", UserId);
        if UsuarioGtask.FindFirst() then begin
            GrupoUsuario := UsuarioGtask.Grupo;
            exit(GrupoUsuario <> '');
        end;

        exit(false);
    end;

    procedure ActualizarGruposTareasExistentes(UserId: Guid; NuevoGrupo: Code[20]): Integer
    var
        Tarea: Record "User Task";
        GrupoAnterior: Code[20];
        TareasActualizadas: Integer;
    begin
        if IsNullGuid(UserId) then
            exit(0);

        Tarea.Reset();
        Tarea.SetRange("Assigned To", UserId);
        if Tarea.FindSet(true) then
            repeat
                GrupoAnterior := Tarea.Grupo;
                if NuevoGrupo <> '' then
                    Tarea.Grupo := NuevoGrupo
                else
                    Clear(Tarea.Grupo);
                if Tarea.Grupo <> GrupoAnterior then begin
                    Tarea.Modify(true);
                    TareasActualizadas += 1;
                end;
            until Tarea.Next() = 0;

        exit(TareasActualizadas);
    end;

    [EventSubscriber(ObjectType::Page, Page::"Crear Visita Emplazamiento", 'OnAfterFinishPage', '', false, false)]
    local procedure OnAfterFinishPage(var Task: Record "To-do")
    var
        gTask: Codeunit Gtask;
        RecRef: RecordRef;
        UserSetups: Record "User Setup";
        Users: record User;
    begin
        If Task.Emplazamiento Then begin
            If Task."Proxima visita" <> 0D Then begin
                RecRef.Gettable(Task);
                UserSetups.SetRange("Salespers./Purch. Code", Task."Salesperson Code");
                UserSetups.FindFirst();
                Users.SetRange("User Name", UserSetups."User ID");
                Users.FindFirst();
                Gtask.CrearTareaVisita(RecRef, Task."Descripción Visita", 'TECNICO', 'TECNICO', Task.Description, 'VISITA', false, '', Task."Proxima visita", Task."Start Time", Users."User Security ID");

            end;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"To-Do", 'OnCreateTaskFromTaskOnBeforeStartWizard', '', false, false)]
    local procedure OnCreateTaskFromTaskOnBeforeStartWizard(var Task: Record "To-do"; var FromTask: Record "To-do")
    begin
        Task.Id_Tabla := FromTask.Id_Tabla;
        Task.Tabla := FromTask.Tabla;
        If Task.Tabla = Database::"User Task" then begin
            Task."Start Time" := FromTask."Start Time";
            Task.Emplazamiento := true;
            Task.Type := Task.Type::"Phone Call";
            Task.Date := FromTask.Date;
            If Task.date = 0D then Task.Date := WorkDate();
            Task.Duration := 60 * 1000 * 60;
            Task."Ending Date" := Task.Date;
            Task."Ending Time" := DT2Time(CreateDateTime(Task.date, Task."Start Time") + Task.Duration);
        end;

    end;

    [EventSubscriber(ObjectType::Table, Database::"To-Do", 'OnBeforeRunCreateTaskPage', '', false, false)]
    local procedure OnBeforeRunCreateTaskPage(var Task: Record "To-do"; var IsHandled: Boolean)
    var
        Emplazamientos: Record Emplazamientos;
        UserSetup: Record "User Setup";
    begin
        If Task."Tabla" = Database::"User Task" then begin
            IsHandled := true;
            Task.SetRange("Id_Tabla", Task."Id_Tabla");
            if Task.GetFilter("Contact No.") <> '' then begin
                Emplazamientos.SetRange("Nº Emplazamiento", Task.GetFilter("Contact No."));
                if Emplazamientos.FindFirst() then begin
                    Task."Wizard Contact Name" := Emplazamientos."Descripción";
                    Task."Contact No." := Emplazamientos."Nº Emplazamiento";

                    If UserSetup.Get(UserId) Then
                        Task."Salesperson Code" := UserSetup."Salespers./Purch. Code";
                    Task.Date := Today;
                    Task.Emplazamiento := true;
                    Task.Modify();
                    Commit();
                end;
            end;

            if PAGE.RunModal(PAGE::"Create Chat", Task) = ACTION::OK then;
        end else begin
            if Not Task.Emplazamiento Then exit;
            IsHandled := true;
            Task.SetRange("Id_Tabla", Task."Id_Tabla");
            if Task.GetFilter("Contact No.") <> '' then begin
                Emplazamientos.SetRange("Nº Emplazamiento", Task.GetFilter("Contact No."));
                if Emplazamientos.FindFirst() then begin
                    Task."Wizard Contact Name" := Emplazamientos."Descripción";
                    Task."Contact No." := Emplazamientos."Nº Emplazamiento";
                    If UserSetup.Get(UserId) Then
                        Task."Salesperson Code" := UserSetup."Salespers./Purch. Code";
                    Task.Date := Today;
                    Task.Emplazamiento := true;
                    Task.Modify();
                    Commit();
                end;
            end;
            if PAGE.RunModal(PAGE::"Crear Visita Emplazamiento", Task) = ACTION::OK then;
        end;

    end;

    [EventSubscriber(ObjectType::Report, Report::"Visitas Emplazamientos", 'OnAfterSetDescrtiption', '', false, false)]
    procedure OnAfterSetDescrtiption(var Resource: Record "To-do"; var TCateg: Text; var TProhibiciones: Text)
    var
        UserTask: Record "User Task";
    begin
        If Resource.Tabla = Database::"User Task" then begin
            If Not UserTask.Get(Resource."Id_Tabla") Then exit;
            TCateg := 'Fecha:';
            TProhibiciones := 'Nº emplazamiento:';
        end;
    end;

    [EventSubscriber(ObjectType::Report, Report::"Visitas Emplazamientos", 'OnAfterSetFecha', '', false, false)]
    procedure OnAfterSetFecha(var Resource: Record "To-do"; var TCateg: Text)
    var
        UserTask: Record "User Task";
        Recurso: Record "Resource";
        Emplzazamientos: Record Emplazamientos;
        Pnel: Record "PNEL";
    begin
        If Resource.Tabla = Database::"User Task" then begin
            If Not UserTask.Get(Resource."Id_Tabla") Then exit;
            Case UserTask."Object ID" of
                Page::"Resource Card":
                    begin
                        If Recurso.Get(UserTask.Id_record) Then TCateg := Recurso."Nº Emplazamiento";

                    end;
                Page::"Ficha emplazamiento":
                    begin
                        If Emplzazamientos.Get(UserTask.Id_record) Then TCateg := Emplzazamientos."Nº Emplazamiento";
                    end;
                Page::"PNEL Emplazamientos":
                    begin
                        If Pnel.Get(UserTask.Id_record) Then TCateg := Pnel."Nº Emplazamiento";
                    end;

            End;
            TCateg := 'Fecha:';
        end;
    end;

    [EventSubscriber(ObjectType::Report, Report::"Visitas Emplazamientos", 'OnAfterSetTitulo', '', false, false)]
    procedure OnAfterSetTitulo(var Resource: Record "To-do"; var TCateg: Text)
    begin
        If Resource.Tabla = Database::"User Task" then begin
            TCateg := 'Chat tareas';
        end;
    end;

    [EventSubscriber(ObjectType::Page, Page::"Imagenes Orden fijacion", 'OnBeforeImportWithFilter', '', false, false)]

    local procedure OnBeforeImportWithFilter(var Rec: Record "Imagenes Orden fijación"; Esincidencia: Boolean; var VallaFijada: Boolean; var IsHandled: Boolean)
    var
        Files: JsonArray;
        FileObject: JsonObject;
        JsonToken: JsonToken;
        i: Integer;
        FileContent: Text;
        MultibleUpload: Page Upload;
        filesJson: Text;
        Base64Convert: Codeunit "Base64 Convert";
        OutStream: OutStream;
        TempBlob: Codeunit "Temp Blob";
        FileName: Text;
        DocStream: InStream;
        Norden: Integer;
        NImagen: Integer;
        DocumentAttachment: Record "Imagenes Orden fijación";
        Control: Codeunit "ControlProcesos";
    begin
        IsHandled := true;
        MultibleUpload.RunModal();
        filesJson := MultibleUpload.filestoBc();
        if Files.ReadFrom(filesJson) then begin
            for i := 0 to Files.Count - 1 do begin
                Files.Get(i, JsonToken);
                FileObject := JsonToken.AsObject();

                FileObject.Get('name', JsonToken);
                FileName := JsonToken.AsValue().AsText();
                FileObject.Get('content', JsonToken);
                FileContent := JsonToken.AsValue().AsText();
                TempBlob.CreateOutStream(OutStream);
                Base64Convert.FromBase64(FileContent, OutStream);
                if FileName <> '' then BEGIN
                    iF Rec."Nº Imagen" = 0 then begin
                        Rec."Nº Imagen" := -1;
                        Rec.Insert();
                        Norden := Rec."Nº Orden";
                        DocumentAttachment.SetRange("Nº Orden", Rec."Nº Orden");
                        Rec.Delete();
                        If DocumentAttachment.FindSet() then
                            NImagen := DocumentAttachment."Nº Imagen"
                        else
                            NImagen := 0;
                    end;
                    If Norden = 0 Then Norden := Rec."Nº Orden";
                    Rec.Init();
                    NImagen := NImagen + 1;
                    Rec."Nº Orden" := Norden;
                    Rec."Nº Imagen" := NImagen;
                    Rec."Nombre" := FileName;
                    If Rec.Nombre = '' Then Rec.Nombre := Format(NImagen);
                    Rec."Valla Fijada" := VallaFijada;
                    Rec."Es Incidencia" := EsIncidencia;
                    TempBlob.CreateInStream(DocStream);
#If CLEAN27
                    Control.InsertAttachment(Rec, DocStream, FileName, true);
#else
                    Rec.InsertAttachment(DocStream, FileName, true);
#endif
                end;
                Clear(TempBlob);
                Clear(OutStream);
            end;
        end;
        FileName := '';

    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", 'OnAfterSendVendor', '', false, false)]
    local procedure OnAfterSendVendor(ReportUsage: Integer; RecordVariant: Variant; DocNo: Code[20]; ToVendor: Code[20]; DocName: Text[150]; VendorNoFieldNo: Integer; DocumentNoFieldNo: Integer; DocumentSendingProfile: Record "Document Sending Profile")
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Job: Record Job;
        Contratos: Record "Sales Header";
        LineCount: Integer;
        RecRef: RecordRef;
        Control: Codeunit "Controlprocesos";
    begin
        RecRef.GetTable(RecordVariant);
        If RecRef.Number <> Database::"Purchase Header" then exit;
        If Not PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, DocNo) then exit;
        //Control.CompruebaPermisos(UserSecurityId(), 'ENVIARALTALLER', CompanyName);

        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("Enviado a Taller", false);
        PurchaseLine.SetRange("Validado PB", false);

        if PurchaseLine.FindSet() then begin
            repeat
                if Not PurchaseLine."Enviado a Taller" then begin
                    LineCount += 1;
                    PurchaseLine."Enviado a Taller" := true;
                    PurchaseLine."Empresa" := CompanyName;
                    PurchaseLine.Modify();
                end;
            until PurchaseLine.Next() = 0;
        end;
        If not Job.Get(PurchaseHeader."Nº Proyecto") then exit;
        Contratos.SetRange("Nº Proyecto", Job."No.");
        if Not Contratos.FindFirst() then exit;

        // Enviar correo al comercial
        EnviaCorreoComercial('Cambio de estado del contrato', Contratos, Contratos."Salesperson Code", true, 'Pedido Enviado al Proveedor', '');

    end;

    [EventSubscriber(ObjectType::Page, Page::"Doc. Attachment List FactBox", 'OnAfterGetRecRefFail', '', false, false)]
    local procedure OnAfterGetRecRefFail(var DocumentAttachment: Record "Document Attachment"; var RecRef: RecordRef)
    var
        "Task": Record "User Task";
        TimeSheetLine: Record "Time Sheet Line";
        TimeSheetHeader: Record "Time Sheet Header";
        MsgWA: Record "Mensaje WhatsApp";
        Incidencia: Record Incidencias;

    begin

        If DocumentAttachment."Table ID" = Database::"User Task" then begin
            RecRef.Open(Database::"User Task");
            Task.SetRange("No.", DocumentAttachment."No.");
            If Task.FindFirst() then
                RecRef.GetTable("Task");
        end;
        If DocumentAttachment."Table ID" = Database::"Time Sheet Line" then begin
            RecRef.Open(Database::"Time Sheet Line");
            TimeSheetLine.SetRange("Job No.", DocumentAttachment."No.");
            if DocumentAttachment."Line No." <> 0 then
                TimeSheetLine.SetRange("Job Line No.", DocumentAttachment."Line No.");
            If TimeSheetLine.FindFirst() then
                RecRef.GetTable(TimeSheetLine);
        end;
        If DocumentAttachment."Table ID" = Database::"Time Sheet Header" then begin
            RecRef.Open(Database::"Time Sheet Header");
            TimeSheetHeader.SetRange("No.", DocumentAttachment."No.");
            If TimeSheetHeader.FindFirst() then
                RecRef.GetTable(TimeSheetHeader);
        end;
        If DocumentAttachment."Table ID" = Database::"Mensaje WhatsApp" then begin
            RecRef.Open(Database::"Mensaje WhatsApp");
            MsgWA.SetRange("No. doc. adjuntos", DocumentAttachment."No.");
            If MsgWA.FindFirst() then
                RecRef.GetTable(MsgWA);
        end;
        If DocumentAttachment."Table ID" = Database::Incidencias then begin
            RecRef.Open(Database::Incidencias);
            if Incidencia.Get(DocumentAttachment."No.") then
                RecRef.GetTable(Incidencia);
        end;


    end;

    [EventSubscriber(ObjectType::Page, Page::"Doc. Attachment List Factbox", 'OnBeforeDrillDown2', '', false, false)]
    local procedure OnBeforeDrillDown2(DocumentAttachment: Record "Document Attachment"; var RecRef: RecordRef)
    var
        "Task": Record "User Task";
        TimeSheetLine: Record "Time Sheet Line";
        TimeSheetHeader: Record "Time Sheet Header";
        MsgWA: Record "Mensaje WhatsApp";
        Incidencia: Record Incidencias;

    begin

        If DocumentAttachment."Table ID" = Database::"User Task" then begin
            RecRef.Open(Database::"User Task");
            Task.SetRange("No.", DocumentAttachment."No.");
            If Task.FindFirst() then
                RecRef.GetTable("Task");
        end;
        If DocumentAttachment."Table ID" = Database::"Time Sheet Line" then begin
            RecRef.Open(Database::"Time Sheet Line");
            TimeSheetLine.SetRange("Job No.", DocumentAttachment."No.");
            If DocumentAttachment."Line No." <> 0 then
                TimeSheetLine.SetRange("Job Line No.", DocumentAttachment."Line No.");
            If TimeSheetLine.FindFirst() then
                RecRef.GetTable(TimeSheetLine);
        end;
        If DocumentAttachment."Table ID" = Database::"Time Sheet Header" then begin
            RecRef.Open(Database::"Time Sheet Header");
            TimeSheetHeader.SetRange("No.", DocumentAttachment."No.");
            If TimeSheetHeader.FindFirst() then
                RecRef.GetTable(TimeSheetHeader);
        end;
        If DocumentAttachment."Table ID" = Database::Incidencias then begin
            RecRef.Open(Database::Incidencias);
            if Incidencia.Get(DocumentAttachment."No.") then
                RecRef.GetTable(Incidencia);
        end;



    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task", 'OnAfterValidateEvent', 'Id', false, false)]
    local procedure OnAffterValidate(var Rec: Record "User Task")
    begin
        Rec."No." := Format(Rec.ID);
    end;

    [EventSubscriber(ObjectType::Page, Page::"Document Attachment Details", 'OnAfterOpenForRecRef', '', false, false)]
    local procedure OnAfterOpenForRecRef(var DocumentAttachment: Record "Document Attachment"; var RecRef: RecordRef; var FlowFieldsEditable: Boolean)
    var
        "Task": Record "User Task";
        TimeSheetLine: Record "Time Sheet Line";
        TimeSheetHeader: Record "Time Sheet Header";
        MsgWA: Record "Mensaje WhatsApp";
        Incidencia: Record Incidencias;
        NroAdj: Integer;

    begin
        If DocumentAttachment."Table ID" = Database::"User Task" then begin
            Task.SetRange("No.", DocumentAttachment."No.");
            If Task.FindFirst() then
                RecRef.GetTable("Task");
        end;
        If DocumentAttachment."Table ID" = Database::"Time Sheet Line" then begin
            RecRef.Open(Database::"Time Sheet Line");
            TimeSheetLine.SetRange("Job No.", DocumentAttachment."No.");
            If DocumentAttachment."Line No." <> 0 then
                TimeSheetLine.SetRange("Job Line No.", DocumentAttachment."Line No.");
            If TimeSheetLine.FindFirst() then
                RecRef.GetTable(TimeSheetLine);
        end;
        If DocumentAttachment."Table ID" = Database::"Mensaje WhatsApp" then begin
            if Evaluate(NroAdj, DocumentAttachment."No.") then begin
                MsgWA.SetRange("Nº registro adjuntos", NroAdj);
                If MsgWA.FindFirst() then
                    RecRef.GetTable(MsgWA);
            end;
        end;
        If DocumentAttachment."Table ID" = Database::"Time Sheet Header" then begin
            RecRef.Open(Database::"Time Sheet Header");
            TimeSheetHeader.SetRange("No.", DocumentAttachment."No.");
            If TimeSheetHeader.FindFirst() then
                RecRef.GetTable(TimeSheetHeader);
        end;
        If RecRef.Number = Database::Incidencias then begin
            DocumentAttachment.SetRange("Table ID", Database::Incidencias);
            DocumentAttachment.SetRange("No.", RecRef.Field(Incidencia.FieldNo("No.")).Value());
            FlowFieldsEditable := true;
        end;

    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Attachment", 'OnAfterInitFieldsFromRecRef', '', false, false)]
    local procedure DocAttOnAfterInitFieldsFromRecRef(var DocumentAttachment: Record "Document Attachment"; var RecRef: RecordRef)
    var
        Incidencia: Record Incidencias;
    begin
        if RecRef.Number = Database::Incidencias then
            DocumentAttachment.Validate("No.", RecRef.Field(Incidencia.FieldNo("No.")).Value());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Document Attachment Mgmt", 'OnAfterSetDocumentAttachmentFiltersForRecRefInternal', '', false, false)]
    local procedure OnAfterSetDocumentAttachmentFiltersForRecRefInternal(var DocumentAttachment: Record "Document Attachment"; RecordRef: RecordRef; GetRelatedAttachments: Boolean)
    var
        FieldRef: FieldRef;
        RecNo: Code[20];
        LineNo: Integer;
        UserTask: Record "User Task";
        TimeSheetLine: Record "Time Sheet Line";
        TimeSheetHeader: Record "Time Sheet Header";
        MensajeWA: Record "Mensaje WhatsApp";
        Incidencia: Record Incidencias;
    begin
        If RecordRef.Number = Database::"User Task" then begin
            FieldRef := RecordRef.Field(UserTask.FieldNo("No."));
            RecNo := FieldRef.Value();
            DocumentAttachment.SetRange("No.", RecNo);
        end;
        If DocumentAttachment."Table ID" = Database::"Time Sheet Line" then begin
            FieldRef := RecordRef.Field(TimeSheetLine.FieldNo("Job No."));
            RecNo := FieldRef.Value();
            DocumentAttachment.SetRange("No.", RecNo);
            FieldRef := RecordRef.Field(TimeSheetLine.FieldNo("Job Line No."));
            LineNo := FieldRef.Value();
            if LineNo > 0 then
                DocumentAttachment.SetRange("Line No.", LineNo);
        end;
        If RecordRef.Number = Database::"Mensaje WhatsApp" then begin
            FieldRef := RecordRef.Field(MensajeWA.FieldNo("Nº registro adjuntos"));
            DocumentAttachment.SetRange("No.", Format(FieldRef.Value()));
        end;
        If RecordRef.Number = Database::"Time Sheet Header" then begin
            FieldRef := RecordRef.Field(TimeSheetHeader.FieldNo("No."));
            RecNo := FieldRef.Value();
            DocumentAttachment.SetRange("No.", RecNo);
        end;
        If RecordRef.Number = Database::Incidencias then begin
            FieldRef := RecordRef.Field(Incidencia.FieldNo("No."));
            RecNo := FieldRef.Value();
            DocumentAttachment.SetRange("No.", RecNo);
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Document Attachment Mgmt", 'OnAfterTableHasNumberFieldPrimaryKey', '', false, false)]
    local procedure OnAfterTableHasNumberFieldPrimaryKey(TableNo: Integer; var Result: Boolean; var FieldNo: Integer)
    var
        UserTask: Record "User Task";
        TimeSheetLine: Record "Time Sheet Line";
        TimeSheetHeader: Record "Time Sheet Header";
        MensajeWA: Record "Mensaje WhatsApp";
        Incidencia: Record Incidencias;
    begin
        If TableNo = Database::"User Task" then begin
            Result := true;
            FieldNo := UserTask.FieldNo("No.");
        end;
        If TableNo = Database::"Time Sheet Line" then begin
            Result := true;
            FieldNo := TimeSheetLine.FieldNo("Job No.");
        end;
        If TableNo = Database::"Mensaje WhatsApp" then begin
            Result := true;
            FieldNo := MensajeWA.FieldNo("Nº registro adjuntos");
        end;
        If TableNo = Database::"Time Sheet Header" then begin
            Result := true;
            FieldNo := TimeSheetHeader.FieldNo("No.");
        end;
        If TableNo = Database::Incidencias then begin
            Result := true;
            FieldNo := Incidencia.FieldNo("No.");
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task Group Member", 'OnAfterValidateEvent', 'User Security Id', false, false)]
    local procedure OnAfterValidateEvent(var Rec: Record "User Task Group Member")
    var
        UserGtaskMalla: Record UsuariosGtask;

    begin
        UserGtaskMalla.ChangeCompany('Malla Publicidad');
        If not IsNullGuid(Rec."User Security ID") then begin
            UserGtaskMalla.SetRange("Id Usuario", Rec."User Security ID");
            If UserGtaskMalla.FindSet() then begin
                Rec.Departamento := UserGtaskMalla.Departamento;
                Rec.Supervisor := UserGtaskMalla.Supervisor;
                Rec.Responsable := UserGtaskMalla.Responsable;

            end;
        END;
    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task", 'OnBeforeModifyEvent', '', false, false)]
    local procedure UserTaskOnBeforeModifyEvent(var Rec: Record "User Task"; var xRec: Record "User Task"; RunTrigger: Boolean)
    var
        ColaGtaskEstado: Codeunit ColaGtaskEstado;
    begin
        if (Rec.Estado = Rec.Estado::Finalizado) and (xRec.Estado <> xRec.Estado::Finalizado) then begin
            Rec."Fecha Cambio" := CurrentDateTime;
            if ColaGtaskEstado.EstaSuprimido() then
                Rec."Fecha Comunicado Cambio" := Rec."Fecha Cambio";
            if Rec."Completed DateTime" = 0DT then
                Rec."Completed DateTime" := Rec."Fecha Cambio";
            if Rec."Percent Complete" < 100 then
                Rec."Percent Complete" := 100;
        end;
        if not RunTrigger then
            exit;
        if Rec.Id_Tarea = '' then
            exit;
        if ColaGtaskEstado.EstaSuprimido() then
            exit;
        // El cambio local queda por delante de la última bajada de Gtask.
        Rec."Fecha Cambio" := CurrentDateTime;
        if Rec."Fecha Cambio" <= Rec."Fecha Comunicado Cambio" then
            Rec."Fecha Cambio" := Rec."Fecha Comunicado Cambio" + UnMilisegundo();
    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task", 'OnAfterModifyEvent', '', false, false)]
    procedure UserTaskOnAfterModifyEvent(var Rec: Record "User Task"; var xRec: Record "User Task"; RunTrigger: Boolean)
    var
        OrdenFijacion: Record "Orden fijación";
        ColaGtaskEstado: Codeunit ColaGtaskEstado;
    begin
        // Modify(false) de la cola no debe tocar órdenes ni reencolar: evita el error
        // "acabamos de actualizar esta página" en Job Queue.
        if not RunTrigger then
            exit;
        if Rec.Id_Tarea <> '' then
            if (Rec.OrdenFijacion <> 0) and (Rec.Reserva <> 0) then
                if OrdenFijacion.Get(Rec.OrdenFijacion, Rec.Reserva) then begin
                    OrdenFijacion."Tiene Task" := true;
                    OrdenFijacion."Estado Tarea" := Rec.Estado;
                    OrdenFijacion.Modify();
                end;
        if Rec.Id_Tarea = '' then
            exit;
        if ColaGtaskEstado.EstaSuprimido() then
            exit;
        EncolarActualizacionGtask(Rec);
    end;

    local procedure UnMilisegundo(): Duration
    begin
        exit(1);
    end;

    local procedure EncolarActualizacionGtask(Rec: Record "User Task")
    var
        Ficheros: Record Ficheros;
    begin
        Ficheros.SetRange(Proceso, 'UPDATEGTASK');
        Ficheros.SetRange(Procesado, false);
        Ficheros.SetRange("Incoming Entry No.", Rec.ID);
        if not Ficheros.IsEmpty() then
            exit;
        UpdateTaskGtaskBak(Rec.Id_Tarea, Rec.ID);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Attachment", 'OnAfterModifyEvent', '', false, false)]
    procedure DocumentAttachmentOnAfterModifyEvent(var Rec: Record "Document Attachment"; var xRec: Record "Document Attachment"; RunTrigger: Boolean)
    var
        Tareas: Record "User Task";
        TimeSheetLine: Record "Time Sheet Line";
        TimeSheetHeader: Record "Time Sheet Header";
        ColaGtaskEstado: Codeunit ColaGtaskEstado;
    begin
        If Rec.IsTemporary() then exit;
        If Rec."Document Flow Service" Then exit;
        if ColaGtaskEstado.EstaSuprimido() then
            exit;
        If Rec."Table ID" = Database::"User Task" then begin
            Tareas.SetRange("No.", Rec."No.");
            If Tareas.FindFirst() then
                if Tareas."Id_Tarea" <> '' then
                    Gtask.GetSetDocattchment(Tareas, Tareas.Id_Tarea);
        end;
        If Rec."Table ID" = Database::"Time Sheet Line" then begin
            TimeSheetLine.SetRange("Job No.", Rec."No.");
            If TimeSheetLine."Job Line No." > 0 then
                TimeSheetLine.SetRange("Job Line No.", Rec."Line No.");
            If TimeSheetLine.FindFirst() then
                GetSetDocattchmentParteTrabajo(Database::"Time Sheet Line", TimeSheetLine.RecordId);
        end;
        If Rec."Table ID" = Database::"Time Sheet Header" then begin
            TimeSheetHeader.SetRange("No.", Rec."No.");
            If TimeSheetHeader.FindFirst() then
                GetSetDocattchmentParteTrabajo(Database::"Time Sheet Header", TimeSheetHeader.RecordId);
        end;

    end;
    //IsertAttachment
    [EventSubscriber(ObjectType::Table, Database::"Document Attachment", 'OnAfterInsertEvent', '', false, false)]
    procedure DocumentAttachmentOnAfterInsertEvent(var Rec: Record "Document Attachment"; RunTrigger: Boolean)
    var
        Tareas: Record "User Task";
        TimeSheetLine: Record "Time Sheet Line";
        TimeSheetHeader: Record "Time Sheet Header";
        ColaGtaskEstado: Codeunit ColaGtaskEstado;
    begin
        If Rec.IsTemporary() then exit;
        If Rec."Document Flow Service" Then exit;
        if ColaGtaskEstado.EstaSuprimido() then
            exit;
        If Rec."Table ID" = Database::"User Task" then begin
            Tareas.SetRange("No.", Rec."No.");
            If Tareas.FindFirst() then
                if Tareas."Id_Tarea" <> '' then
                    if Rec."Url" <> '' then
                        If Rec."File Name" <> '' then
                            Gtask.GetSetDocattchment(Tareas, Tareas.Id_Tarea);
        end;
        If Rec."Table ID" = Database::"Time Sheet Line" then begin
            TimeSheetLine.SetRange("Job No.", Rec."No.");
            If TimeSheetLine."Job Line No." > 0 then
                TimeSheetLine.SetRange("Job Line No.", Rec."Line No.");
            If TimeSheetLine.FindFirst() then
                GetSetDocattchmentParteTrabajo(Database::"Time Sheet Line", TimeSheetLine.RecordId);
        end;
        If Rec."Table ID" = Database::"Time Sheet Header" then begin
            TimeSheetHeader.SetRange("No.", Rec."No.");
            If TimeSheetHeader.FindFirst() then
                GetSetDocattchmentParteTrabajo(Database::"Time Sheet Header", TimeSheetHeader.RecordId);
        end;

    end;

    [EventSubscriber(ObjectType::Table, Database::"To-Do", 'OnAfterModifyEvent', '', false, false)]
    procedure ToDoOnAfterModifyEvent(var Rec: Record "To-Do"; var xRec: Record "To-Do"; RunTrigger: Boolean)
    var
        Tareas: Record "User Task";

    begin
        If Rec.IsTemporary() then exit;
        If Rec."All Day Event" Then exit;
        If Rec."Tabla" = Database::"User Task" Then begin
            Tareas.SetRange("No.", Rec."No.");
            If Tareas.Get(Rec.Id_Tabla) then
                if Tareas."Id_Tarea" <> '' then
                    Gtask.GetSetChat(Tareas, Tareas.Id_Tarea);
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"To-Do", 'OnAfterInsertEvent', '', false, false)]
    procedure ToDoOnAfterInsertEvent(var Rec: Record "To-Do"; RunTrigger: Boolean)
    var
        Tareas: Record "User Task";

    begin
        If Rec.IsTemporary() then exit;
        If Rec."All Day Event" Then exit;
        If Rec."Tabla" = Database::"User Task" Then begin
            Tareas.SetRange("No.", Rec."No.");
            If Tareas.Get(Rec.Id_Tabla) then
                if Tareas."Id_Tarea" <> '' then
                    If Rec."Descripción Visita" <> '' then
                        Gtask.GetSetChat(Tareas, Tareas.Id_Tarea);

        end;
    end;


    #endregion eventos




    procedure UpdateTaskGtask(idTarea: Text; IdKey: Integer): Boolean
    begin
        exit(UpdateTaskGtaskEnEmpresa(idTarea, IdKey, CompanyName));
    end;

    procedure UpdateTaskGtaskEnEmpresa(idTarea: Text; IdKey: Integer; Empresa: Text): Boolean
    var
        RestApi: Codeunit "Control Ocr";
        CompanyInfo: Record "Company Information";
        RequestType: Option Get,patch,put,post,delete;
        Name: Text;
        Value1: Text;
        i: Integer;
        a: Integer;
        Json: Text;
        Id: Text;
        Link: Record "Data Migration Error";
        IdLink: Integer;
        Tareas: Record "User Task";
        UserMalla: Record UsuariosGtask;
        Desde: DateTime;
        JsonObjt: JsonObject;
        responsable: Text;
        Supervisor: Text;
        departament: Text;
        service: Text;
        DesdeF: Date;
        Hastaf: Date;
        Dias: Integer;
        rIncidencia: Record Incidencias;
    begin
        CompanyInfo.Get();
        if (Empresa <> '') and (Empresa <> CompanyName) then
            Tareas.ChangeCompany(Empresa);
        If Tareas.Get(IdKey) then Begin
            Clear(JsonObjt);
            Case Tareas.Estado Of
                Tareas.Estado::Pendiente:
                    begin
                        JsonObjt.Add('state', 'PENDING');
                    end;
                Tareas.Estado::"En Proceso":
                    begin
                        JsonObjt.Add('state', 'INPROCESS');
                    end;
                Tareas.Estado::Finalizado:
                    begin
                        JsonObjt.Add('state', 'FINISHED');
                        JsonObjt.Add('finishedAt', Gtask.Hora(Gtask.FechaCierreParaGtask(Tareas)));
                    end;
            end;
            JsonObjt.Add('description', Tareas.Title);
            JsonObjt.Add('observation', Tareas.GetDescription);
            UserMalla.ChangeCompany('Malla Publicidad');
            UserMalla.Setrange("Id Usuario", Tareas."Assigned To");
            If UserMalla.FindFirst() then
                responsable := UserMalla."Id Gtask";
            UserMalla.Setrange("Id Usuario", Tareas."Supervisor");
            If UserMalla.FindFirst() then
                Supervisor := UserMalla."Id Gtask";
            JsonObjt.Add('user', responsable);
            JsonObjt.Add('supervisor', "Supervisor");
            departament := Tareas.Departamento;
            service := Tareas.Servicio;
            If (departament <> '') and (service <> '') then begin
                Gtask.CrearDepartamnetoyServicio(departament, service);
                JsonObjt.Add('department', Departament);
                JsonObjt.Add('service', service);
                JsonObjt.Add('date', Gtask.Hora(Tareas."Start DateTime"));
                //startDate
                JsonObjt.Add('startDate', Gtask.Hora(Tareas."Start DateTime"));
            end;
            DesdeF := Variant2Date(Tareas."Start DateTime");
            if DesdeF = 0D then begin
                DesdeF := Variant2Date(CurrentDateTime);
            end;
            Hastaf := Variant2Date(TareaS."Due DateTime");
            //LO MISMO PARA HASTA
            if HastaF = 0D then begin
                HastaF := Variant2Date(CurrentDateTime);
            end;
            Dias := HastaF - DesdeF;
            JsonObjt.Add('daysToPerform', Dias + 1);
            JsonObjt.Add('bc', true);
            Gtask.AgregarChecklistTareaAJsonObject(JsonObjt, Tareas);

            JsonObjt.WriteTo(Json);
            Clear(RestApi);

            Json := RestApi.RestApiToken(CompanyInfo."Url Task" + 'task/' + Tareas.Id_Tarea, Gtask.Token(), RequestType::put, Json);
            if Json = '' then
                exit(false);
            if Tareas.Estado in [Tareas.Estado::Finalizado, Tareas.Estado::"En Proceso"] then begin
                rIncidencia.SetRange("Id Tarea Gtask", Tareas.Id_Tarea);
                if rIncidencia.FindFirst() then begin
                    if rIncidencia."Comunicado por EMT" then begin
                        If rIncidencia."Fecha Actuacion" = 0DT Then
                            rIncidencia."Fecha Actuacion" := CurrentDateTime();
                        if rIncidencia."Fecha Actuacion" > CurrentDateTime() then
                            rIncidencia."Fecha Actuacion" := CurrentDateTime();
                        rIncidencia.Modify();
                    end else begin
                        rIncidencia."Fecha Actuacion" := CurrentDateTime();
                        rIncidencia.Modify();
                    end;
                end;
            end;
            exit(true);
        End;
        exit(false);
    end;

    procedure BusCaUsuario(Id: Text; var UserGtaskMalla: Record UsuariosGtask)
    var
        SalesPerson: Record "Salesperson/Purchaser";
        User: Record User;
        UserSetup: Record "User Setup";
        IdUser: Text;
    begin
        UserGtaskMalla.SetRange("Id Gtask", Id);
        If not UserGtaskMalla.FindFirst() Then begin
            UserGtaskMalla.Init();
            UserGtaskMalla."Id Gtask" := Id;
            UserGtaskMalla."Id Usuario" := CreateGuid();
            UserGtaskMalla.Insert(true);
            SalesPerson.SetFilter(Code, '%1', '7*');
            If SalesPerson.FindLast() then begin
                UserGtaskMalla.Tecnico := IncStr(SalesPerson.Code);
                UserGtaskMalla.Modify();
                SalesPerson.Init();
                SalesPerson.Code := UserGtaskMalla.Tecnico;
                SalesPerson.Name := 'Técnico Gtask';
                SalesPerson.Insert(true);
            end else begin
                UserGtaskMalla.Tecnico := '7000';
                UserGtaskMalla.Modify();
                SalesPerson.Init();
                SalesPerson.Code := '7000';
                SalesPerson.Name := 'Técnico Gtask';
                SalesPerson.Insert(true);
            end;
            UserGtaskMalla.FindFirst();
            exit;
        end;
        If UserGtaskMalla.Tecnico = '' Then begin
            If User.Get(UserGtaskMalla."Id Usuario") Then begin
                If Not UserSetup.Get(user."User Name") then begin
                    UserSetup.Init();
                    UserSetup."User Id" := User."User Name";
                    UserSetup.Insert(true);
                end;
                If UserSetup."Salespers./Purch. Code" = '' Then begin
                    SalesPerson.SetFilter(Code, '%1', '5*');
                    If SalesPerson.FindLast() then begin
                        UserGtaskMalla.Tecnico := IncStr(SalesPerson.Code);
                        UserGtaskMalla.Modify();
                        SalesPerson.Init();
                        SalesPerson.Code := UserGtaskMalla.Tecnico;
                        SalesPerson.Name := 'Técnico Gtask';
                        SalesPerson.Insert(true);
                    end else begin
                        UserGtaskMalla.Tecnico := '5000';
                        UserGtaskMalla.Modify();
                        SalesPerson.Init();
                        SalesPerson.Code := '5000';
                        SalesPerson.Name := 'Técnico Gtask';
                        SalesPerson.Insert(true);
                    end;
                    UserGtaskMalla.FindFirst();
                    exit;
                end;
                UserGtaskMalla.Tecnico := SalesPerson.Code;
                UserGtaskMalla.Modify();
                UserGtaskMalla.FindFirst();
                UserGtaskMalla.Get(UserGtaskMalla."Id Usuario");
                exit;
            end;
        end;
        exit;
    end;

    procedure CambiaEmpresa(CodeEmpresa: Text): Text;
    var
        Empresas: Record "Company";
        CompanyInfo: Record "Company Information";
    begin
        If CodeEmpresa = '' then
            exit('');
        If Empresas.FindFirst() then
            repeat
                CompanyInfo.ChangeCompany(Empresas.Name);
                CompanyInfo.Get();
                if CompanyInfo."Clave Recursos" = CodeEmpresa then
                    exit(Empresas.Name);
            until Empresas.Next() = 0;
        exit('');
    end;

    local procedure ConstruirObservationDesdePartes(Frequency: Text; Departament: Text; Zone: Text; StopName: Text): Text
    var
        Partes: List of [Text];
        Parte: Text;
        Resultado: Text;
    begin
        if Frequency <> '' then
            Partes.Add('Frecuencia: ' + Frequency);
        if Departament <> '' then
            Partes.Add('Departamento: ' + Departament);
        if Zone <> '' then
            Partes.Add('Zona: ' + Zone);
        if StopName <> '' then
            Partes.Add('Parada: ' + StopName);
        foreach Parte in Partes do
            if Resultado = '' then
                Resultado := Parte
            else
                Resultado += ' | ' + Parte;
        exit(Resultado);
    end;

    /// <summary>
    /// Calcula Fecha Actuacion a partir del texto de frecuencia: número + unidad (h=horas, d=días, w=semanas).
    /// Puede haber espacio opcional entre número y letra (ej. "72h", "72 h", "3 d", "1w").
    /// </summary>
    internal procedure CalcularFechaActuacionDesdeFrecuencia(var rDet: Record Incidencias; Frequency: Text)
    var
        FrecuenciaLimpia: Text;
        Len: Integer;
        Unidad: Text[1];
        NumTexto: Text;
        Num: Decimal;
        Ms: Integer;
    begin
        if Frequency = '' then begin
            //fehca actuancion + 2 semanas
            rDet."Fecha Actuacion" := CurrentDateTime() + 2 * 7 * 24 * 3600 * 1000;
            exit;
        end;
        FrecuenciaLimpia := DelChr(Frequency.Trim(), '=', ' ');
        Len := StrLen(FrecuenciaLimpia);
        if Len < 2 then
            exit;
        Unidad := UpperCase(CopyStr(FrecuenciaLimpia, Len, 1));
        NumTexto := CopyStr(FrecuenciaLimpia, 1, Len - 1);
        if not Evaluate(Num, NumTexto) then
            exit;
        case Unidad of
            'H':
                Ms := Num * 3600 * 1000;
            'D':
                Ms := Num * 24 * 3600 * 1000;
            'W':
                Ms := Num * 7 * 24 * 3600 * 1000;
            else
                exit;
        end;
        rDet."Fecha Actuacion" := CurrentDateTime() + Ms;
    end;


    /// <summary>
    /// Resuelve UsuariosGtask desde JSON. Orden:
    /// 1) empleado / codigo_empleado / nº empleado (enlace con Control de Presencia)
    /// 2) usuariogtask (Id Gtask)
    /// 3) email (fallback)
    /// </summary>
    internal procedure ResolverUsuarioGtaskDesdeJson(JsonTarea: JsonObject; var UserGtaskMalla: Record UsuariosGtask; var ErrorMsg: Text): Boolean
    var
        JsonCampo: JsonToken;
        EmpleadoNo: Code[20];
        EmpleadoTxt: Text;
        UsuarioGtask: Text;
        EmailUsuario: Text;
        Employee: Record Employee;
        Encontrado: Boolean;
    begin
        ErrorMsg := '';
        Clear(UserGtaskMalla);

        EmpleadoTxt := '';
        if JsonTarea.Get('empleado', JsonCampo) then
            EmpleadoTxt := JsonCampo.AsValue().AsText()
        else if JsonTarea.Get('codigo_empleado', JsonCampo) then
            EmpleadoTxt := JsonCampo.AsValue().AsText()
        else if JsonTarea.Get('no_empleado', JsonCampo) then
            EmpleadoTxt := JsonCampo.AsValue().AsText();

        EmpleadoTxt := DelChr(EmpleadoTxt, '<>', ' ');
        if EmpleadoTxt <> '' then begin
            EmpleadoNo := CopyStr(EmpleadoTxt, 1, MaxStrLen(EmpleadoNo));
            UserGtaskMalla.Reset();
            UserGtaskMalla.ChangeCompany('Malla Publicidad');
            UserGtaskMalla.SetRange(Empleado, EmpleadoNo);
            if UserGtaskMalla.FindFirst() then
                exit(true);

            UserGtaskMalla.Reset();
            UserGtaskMalla.ChangeCompany(CompanyName);
            UserGtaskMalla.SetRange(Empleado, EmpleadoNo);
            if UserGtaskMalla.FindFirst() then
                exit(true);

            // Fallback: Employee.UserGtask → UsuariosGtask por Id Gtask
            Employee.Reset();
            if not Employee.ChangeCompany('Malla Publicidad') then
                Employee.ChangeCompany(CompanyName);
            if Employee.Get(EmpleadoNo) and (Employee.UserGtask <> '') then begin
                UserGtaskMalla.Reset();
                UserGtaskMalla.ChangeCompany('Malla Publicidad');
                UserGtaskMalla.SetRange("Id Gtask", Employee.UserGtask);
                if UserGtaskMalla.FindFirst() then
                    exit(true);
                UserGtaskMalla.ChangeCompany(CompanyName);
                UserGtaskMalla.SetRange("Id Gtask", Employee.UserGtask);
                if UserGtaskMalla.FindFirst() then
                    exit(true);
            end;

            ErrorMsg := 'empleado no encontrado en UsuariosGtask: ' + EmpleadoTxt;
            exit(false);
        end;

        if JsonTarea.Get('usuariogtask', JsonCampo) then begin
            UsuarioGtask := JsonCampo.AsValue().AsText();
            UserGtaskMalla.Reset();
            UserGtaskMalla.ChangeCompany('Malla Publicidad');
            UserGtaskMalla.SetRange("Id Gtask", UsuarioGtask);
            if UserGtaskMalla.FindFirst() then
                exit(true);
            UserGtaskMalla.ChangeCompany(CompanyName);
            UserGtaskMalla.SetRange("Id Gtask", UsuarioGtask);
            if UserGtaskMalla.FindFirst() then
                exit(true);
            ErrorMsg := 'usuariogtask no encontrado: ' + UsuarioGtask;
            exit(false);
        end;

        if JsonTarea.Get('email', JsonCampo) then begin
            EmailUsuario := LowerCase(CopyStr(JsonCampo.AsValue().AsText(), 1, 250));
            Encontrado := false;
            UserGtaskMalla.Reset();
            UserGtaskMalla.ChangeCompany('Malla Publicidad');
            if UserGtaskMalla.FindSet() then
                repeat
                    if LowerCase(UserGtaskMalla.Email) = EmailUsuario then begin
                        Encontrado := true;
                        break;
                    end;
                until UserGtaskMalla.Next() = 0;
            if not Encontrado then begin
                UserGtaskMalla.Reset();
                UserGtaskMalla.ChangeCompany(CompanyName);
                if UserGtaskMalla.FindSet() then
                    repeat
                        if LowerCase(UserGtaskMalla.Email) = EmailUsuario then begin
                            Encontrado := true;
                            break;
                        end;
                    until UserGtaskMalla.Next() = 0;
            end;
            if Encontrado then
                exit(true);
            ErrorMsg := 'email no encontrado en UsuariosGtask: ' + EmailUsuario;
            exit(false);
        end;

        ErrorMsg := 'Falta empleado (codigo_empleado), usuariogtask o email';
        exit(false);
    end;

    /// <summary>
    /// Inserta líneas de checklist en "Checklist Tarea Usuario" desde JSON:
    /// "checklist": [{"text":"..."}, ...] o [{"descripcion":"..."}, ...] o ["texto", ...]
    /// Debe llamarse antes de CrearTareaTecnico para que el POST a Malla incluya el checklist.
    /// </summary>
    internal procedure InsertarChecklistDesdeJson(var Tareas: Record "User Task"; JsonTarea: JsonObject): Boolean
    var
        JsonCampo: JsonToken;
        JsonItemToken: JsonToken;
        JsonItem: JsonObject;
        ChecklistArray: JsonArray;
        ChecklistLine: Record "Checklist Tarea Usuario";
        Categoria: Code[20];
        Texto: Text[250];
        LineNo: Integer;
        Insertadas: Integer;
    begin
        if Tareas.ID = 0 then
            exit(false);
        if not JsonTarea.Get('checklist', JsonCampo) then
            exit(false);
        if JsonCampo.AsArray().Count() = 0 then
            exit(false);

        ChecklistArray := JsonCampo.AsArray();
        Categoria := Tareas."User Task Group Assigned To";
        if Categoria = '' then
            Categoria := Tareas."Categoría";
        if Categoria = '' then
            exit(false);

        ChecklistLine.Reset();
        ChecklistLine.SetRange(Id, Tareas.ID);
        ChecklistLine.SetRange("Categoría", Categoria);
        ChecklistLine.DeleteAll();

        LineNo := 0;
        Insertadas := 0;
        foreach JsonItemToken in ChecklistArray do begin
            Texto := '';
            if JsonItemToken.IsValue() then
                Texto := CopyStr(JsonItemToken.AsValue().AsText(), 1, MaxStrLen(Texto))
            else if JsonItemToken.IsObject() then begin
                JsonItem := JsonItemToken.AsObject();
                if JsonItem.Get('text', JsonCampo) then
                    Texto := CopyStr(JsonCampo.AsValue().AsText(), 1, MaxStrLen(Texto))
                else if JsonItem.Get('descripcion', JsonCampo) then
                    Texto := CopyStr(JsonCampo.AsValue().AsText(), 1, MaxStrLen(Texto))
                else if JsonItem.Get('description', JsonCampo) then
                    Texto := CopyStr(JsonCampo.AsValue().AsText(), 1, MaxStrLen(Texto));
            end;
            Texto := CopyStr(DelChr(Texto, '<>', ' '), 1, MaxStrLen(Texto));
            if Texto <> '' then begin
                LineNo += 10000;
                ChecklistLine.Init();
                ChecklistLine.Id := Tareas.ID;
                ChecklistLine."Categoría" := Categoria;
                ChecklistLine."Nº Línea" := LineNo;
                ChecklistLine."Descripción" := Texto;
                ChecklistLine.Obligatorio := false;
                ChecklistLine.Insert(true);
                Insertadas += 1;
            end;
        end;

        exit(Insertadas > 0);
    end;

    internal procedure ProcesarUnaTareaPost(JsonTarea: JsonObject; var Tareas: Record "User Task"; var ErrorMsg: Text): Boolean
    begin
        exit(ProcesarUnaTareaPostInterno(JsonTarea, Tareas, ErrorMsg, false));
    end;

    /// <summary>
    /// Igual que ProcesarUnaTareaPost pero exige checklist y permite resource vacío / email.
    /// </summary>
    internal procedure ProcesarUnaTareaPostChecklist(JsonTarea: JsonObject; var Tareas: Record "User Task"; var ErrorMsg: Text): Boolean
    begin
        exit(ProcesarUnaTareaPostInterno(JsonTarea, Tareas, ErrorMsg, true));
    end;

    local procedure ProcesarUnaTareaPostInterno(JsonTarea: JsonObject; var Tareas: Record "User Task"; var ErrorMsg: Text; RequiereChecklist: Boolean): Boolean
    var
        JsonCampo: JsonToken;
        UserTaskGroup: Record "User Task Group";
        ResponsabilitiCenter: Record "Responsibility Center";
        WorkCenter: Record "Work Center";
        UserGtaskMalla: Record UsuariosGtask;
        RecordiD: RecordId;
        RecordRef: RecordRef;
        Empresas: Record "Company";
        Resources: Record Resource;
        Gtask: Codeunit Gtask;
        Id: Integer;
        IdTareaGtask: Text[30];
        Description: Text;
        Category: Text;
        Resource: Text;
        FechaHora: DateTime;
        Departamento: Text;
        Servicio: Text;
        Empresa: Text;
        Encontrado: Boolean;
        EsParada: Boolean;
        Emplazamientos: Record "Emplazamientos";
        Categoria: Record "User Task Group";
        Responsable: Guid;
        Supervisor: Guid;
        EmailResponsable: Text;
        EmailSupervisor: Text;
        User: Record User;
        ListadeCorreos: Text;
        TieneChecklist: Boolean;
    begin
        ErrorMsg := '';

        if RequiereChecklist then begin
            if not JsonTarea.Get('checklist', JsonCampo) then begin
                ErrorMsg := 'Falta checklist';
                exit(false);
            end;
            if JsonCampo.AsArray().Count() = 0 then begin
                ErrorMsg := 'checklist vacío';
                exit(false);
            end;
        end;

        // Prioridad de identidad: empleado (Control de Presencia) → usuariogtask → email
        if not ResolverUsuarioGtaskDesdeJson(JsonTarea, UserGtaskMalla, ErrorMsg) then
            exit(false);
        Responsable := UserGtaskMalla."Id Usuario";
        Supervisor := UserGtaskMalla."Id Usuario";
        if not User.Get(UserGtaskMalla."Id Usuario") then begin
            ErrorMsg := 'Id Usuario BC no encontrado para UsuariosGtask ' + UserGtaskMalla."Id Gtask";
            exit(false);
        end;

        If Not JsonTarea.Get('description', JsonCampo) then begin
            ErrorMsg := 'Falta description';
            exit(false);
        end;
        Description := CopyStr(JsonCampo.AsValue().AsText(), 1, 250);

        If Not JsonTarea.Get('category', JsonCampo) then begin
            ErrorMsg := 'Falta category';
            exit(false);

        end;
        Category := JsonCampo.AsValue().AsText();

        If JsonTarea.Get('resource', JsonCampo) then
            Resource := JsonCampo.AsValue().AsText()
        else if RequiereChecklist then
            Resource := ''
        else begin
            ErrorMsg := 'Falta resource';
            exit(false);
        end;
        if JsonTarea.Get('esparada', JsonCampo) then
            EsParada := JsonCampo.AsValue().AsBoolean()
        else
            EsParada := false;
        //PARADA_
        If copystr(Resource, 1, 7) = 'PARADA_' then
            EsParada := true;


        If JsonTarea.Get('fechahora', JsonCampo) Then
            FechaHora := JsonCampo.AsValue().AsDateTime()
        else if JsonTarea.Get('fecha', JsonCampo) Then
            FechaHora := ParseFechaFromJson(JsonCampo.AsValue().AsText())
        else
            FechaHora := CurrentDateTime();

        Departamento := 'TECNICO';
        Servicio := 'TECNICO';
        If JsonTarea.Get('department', JsonCampo) then
            Departamento := JsonCampo.AsValue().AsText();
        If JsonTarea.Get('service', JsonCampo) then
            Servicio := JsonCampo.AsValue().AsText();

        Clear(RecordiD);
        RecordiD := Gtask.RecuperaId(Category, Database::"User Task Group", CompanyName);
        If RecordiD.TableNo = 0 then begin
            If Category = '69807bab6823020012e97858' then begin
                Categoria.Get('REVISION');
                Gtask.InsertLink(Categoria.RecordId, Database::"User Task Group", Category, CompanyName);
                RecordiD := Categoria.RecordId;
            end else if Categoria.Get(CopyStr(Category, 1, MaxStrLen(Categoria.Code))) then
                    RecordiD := Categoria.RecordId
            else begin
                Categoria.Reset();
                Categoria.SetRange(Description, CopyStr(Category, 1, MaxStrLen(Categoria.Description)));
                if Categoria.FindFirst() then
                    RecordiD := Categoria.RecordId
                else begin
                    ErrorMsg := 'category no encontrada: ' + Category;
                    exit(false);
                end;
            end;
        end;
        RecordRef := RecordiD.GetRecord();
        Categoria.get(RecordiD);
        Tareas."User Task Group Assigned To" := RecordRef.Field(UserTaskGroup.FieldNo(Code)).Value;
        Tareas."Categoría" := Tareas."User Task Group Assigned To";

        Encontrado := false;
        Empresa := CompanyName;
        If (not EsParada) and (Resource <> '') then begin
            If Resources.Get(Resource) then
                Encontrado := true
            else begin
                Empresas.FindFirst();
                repeat
                    Resources.ChangeCompany(Empresas.Name);
                    Resources.Reset();
                    If Resources.Get(Resource) then begin
                        Encontrado := true;
                        Empresa := Empresas.Name;
                        break;
                    end;
                until Empresas.Next() = 0;
            end;
        end;
        If EsParada then begin
            If CopyStr(Resource, 1, 7) = 'PARADA_' then
                Resource := CopyStr(Resource, 8);
            If not Emplazamientos.Get(Emplazamientos."Tipo Emplazamiento"::Opis, CopyStr(Resource, 1, 20)) then begin
                ErrorMsg := 'Emplazamiento no encontrado: ' + Resource;
                exit(false);
            end;
        end;

        Tareas.Reset();
        If Tareas.FindLast() Then
            Id := Tareas."Id" + 1
        else
            Id := 1;
        Tareas.Init();
        Tareas."Id" := Id;
        Tareas."Assigned To" := UserGtaskMalla."Id Usuario";
        Tareas.Supervisor := UserGtaskMalla."Id Usuario";
        Tareas."Created By" := UserGtaskMalla."Id Usuario";
        Tareas.Title := Description;
        Tareas.SetDescription(Description);
        Tareas."Start DateTime" := FechaHora;
        Tareas."Due DateTime" := FechaHora;
        Tareas.Estado := Tareas.Estado::Pendiente;
        Tareas.Validate("Created DateTime", CurrentDateTime);
        Tareas.Validate(Priority, Tareas.Priority::High);

        Clear(RecordiD);
        RecordiD := Gtask.RecuperaId(Departamento, Database::"Responsibility Center", CompanyName);
        If RecordiD.TableNo <> 0 then begin
            RecordRef := RecordiD.GetRecord();
            Tareas.Departamento := RecordRef.Field(ResponsabilitiCenter.FieldNo(Code)).Value;
        end else
            Tareas.Departamento := CopyStr(Gtask.InsertarDepartamentoOservicio(Departamento, CompanyName, false), 1, 20);
        Clear(RecordiD);
        RecordiD := Gtask.RecuperaId(Servicio, Database::"Work Center", CompanyName);
        If RecordiD.TableNo <> 0 then begin
            RecordRef := RecordiD.GetRecord();
            Tareas.Servicio := RecordRef.Field(WorkCenter.FieldNo("No.")).Value;
        end else
            Tareas.Servicio := CopyStr(Gtask.InsertarDepartamentoOservicio(Servicio, CompanyName, true), 1, 20);

        If (Resource <> '') and Encontrado then begin
            Tareas.Resource := CopyStr(Resource, 1, 20);
            Tareas.Validate("Object ID", Page::"Resource Card");
            Tareas.Id_record := Resources.RecordId;

        end;
        If EsParada then begin
            //Tareas.Validate("Object ID", Page::"Ficha Parada Bus");
            Emplazamientos.Get(Emplazamientos."Tipo Emplazamiento"::Opis, Resource);
            Tareas.Id_record := Emplazamientos.RecordId;
        end;
        Tareas.Insert(true);
        Tareas."No." := Format(Tareas.ID);
        Tareas."Categoría" := Categoria.Code;
        Tareas."User Task Group Assigned To" := Categoria.Code;
        Tareas.IdQr := 'P_' + Resource;
        Tareas.Modify();
        Commit();

        If (Resource <> '') and Encontrado then begin
            Resources.Reset();
            If not Resources.Get(Resource) then begin
                Resources.ChangeCompany(Empresa);
                Resources.Get(Resource);
            end;
        end;
        if (Tareas.Departamento = '') Or (Tareas.Servicio = '') then begin
            DevuelveSupervisoryResponsable(Responsable, Supervisor, Departamento, Servicio, Categoria.Code, EmailResponsable, EmailSupervisor, User, Tareas, ListadeCorreos);
        end;

        TieneChecklist := InsertarChecklistDesdeJson(Tareas, JsonTarea);
        if RequiereChecklist and not TieneChecklist then begin
            ErrorMsg := 'No se pudo crear el checklist';
            exit(false);
        end;

        IdTareaGtask := Gtask.CrearTareaTecnico(
            Resource, Tareas, Tareas.Departamento, Tareas.Servicio,
            (not RequiereChecklist) or Encontrado);
        If IdTareaGtask <> '' then begin
            Tareas.Get(Tareas.ID);
            Tareas.Id_Tarea := IdTareaGtask;
            Tareas.Modify();
            Commit();
        end;


        exit(true);
    end;


    internal procedure EscribirIncidenciaHistorial(var Incidencias: Record Incidencias; var JsonFormater: Codeunit "Json Text Reader/Writer")
    var
        NombreParada: Text;
    begin
        NombreParada := CopyStr(Format(Incidencias.NombreElemento()), 1, 100);
        JsonFormater.WriteStartObject('');
        JsonFormater.WriteStringProperty('no', Incidencias."No.");
        JsonFormater.WriteStringProperty('idGtask', Incidencias.Id_Gtask);
        JsonFormater.WriteStringProperty('descripcion', Incidencias.Descripción);
        JsonFormater.WriteStringProperty('estado', Format(Incidencias.Estado));
        if Incidencias.Estado = Incidencias.Estado::Cerrada then
            if Incidencias."Fecha Actuacion" = 0DT Then Incidencias."Fecha Actuacion" := CreateDateTime(Incidencias.fecha, 0T);

        if Incidencias.Estado = Incidencias.Estado::Cerrada then
            JsonFormater.WriteStringProperty('fechaResolucion', Format(Incidencias."Fecha Actuacion", 0, '<Year4>-<Month,2>-<Day,2>'))
        else
            JsonFormater.WriteStringProperty('fechaResolucion', '');
        JsonFormater.WriteStringProperty('parada', NombreParada);
        JsonFormater.WriteStringProperty('recurso', Incidencias.Recurso);
        if Incidencias."Fecha Actuacion" <> 0DT then
            JsonFormater.WriteStringProperty('fechaActuacion', Format(Incidencias."Fecha Actuacion", 0, '<Year4>-<Month,2>-<Day,2>T<Hour,2>:<Minute,2>:<Second,2>Z'))
        else
            JsonFormater.WriteStringProperty('fechaActuacion', '');
        JsonFormater.WriteBooleanProperty('comunicadoPorEMT', Incidencias."Comunicado por EMT");
        JsonFormater.WriteBooleanProperty('resuelta', Incidencias.Estado = Incidencias.Estado::Cerrada);
        //peticion
        JsonFormater.WriteBooleanProperty('peticion', Incidencias."Es Peticion");
        if Incidencias."Dosier Origen" <> '' then
            JsonFormater.WriteStringProperty('dosierOrigen', Incidencias."Dosier Origen");
        JsonFormater.WriteEndObject();
    end;


    internal procedure OperarioNombre(ZonaLimpieza: Integer): Text
    var

        ZonasLimpieza: Record "Zonas Limpieza";
        User: Record User;
    begin
        ZonasLimpieza.ChangeCompany('Malla Publicidad');
        ZonasLimpieza.SetRange("Id", ZonaLimpieza);
        if ZonasLimpieza.FindFirst() then
            if not IsNullGuid(ZonasLimpieza.Responsable) then begin
                if User.Get(ZonasLimpieza.Responsable) then
                    exit(User."Full Name");
            end;
        exit('equipoTI');
    end;

    /// <summary>
    /// Procedimiento auxiliar para agregar una tarea al JSON array de resultados
    /// </summary>
    internal procedure AgregarTareaAlJson(var UserTask: Record "User Task"; EmplazamientoRecorid: RecordId; var JsonArray: JsonArray; var UseerTaskTemp: Record "User Task")
    var
        JsonTarea: JsonObject;
        User: Record User;
        UserGtask: Record UsuariosGtask;
        FechaInicio: Date;
        HoraInicio: Time;
        Emplazamientos: Record Emplazamientos;

    begin
        Emplazamientos.Get(EmplazamientoRecorid);
        Clear(JsonTarea);
        JsonTarea.Add('id', UserTask.ID);
        JsonTarea.Add('idTarea', UserTask.Id_Tarea);
        JsonTarea.Add('no', UserTask."No.");
        JsonTarea.Add('title', UserTask.Title);
        JsonTarea.Add('description', UserTask.GetDescription());
        JsonTarea.Add('codigoEmplazamiento', Emplazamientos."Nº Emplazamiento");
        JsonTarea.Add('descripcionEmplazamiento', Emplazamientos."Descripción");
        JsonTarea.Add('zonaLimpieza', Emplazamientos."Zona Limpieza");
        JsonTarea.Add('categoria', UserTask."User Task Group Assigned To");
        JsonTarea.Add('departamento', UserTask.Departamento);
        //qr
        JsonTarea.Add('idQr', UserTask.IdQr);
        JsonTarea.Add('servicio', UserTask.Servicio);
        JsonTarea.Add('estado', Format(UserTask.Estado));
        JsonTarea.Add('puntoX', Emplazamientos.PuntoX);
        JsonTarea.Add('puntoY', Emplazamientos.PuntoY);
        JsonTarea.Add('emplazamiento', Emplazamientos."Nº Emplazamiento");
        //direccion del emplazamiento
        JsonTarea.Add('direccion', Emplazamientos."Ubicación");
        JsonTarea.Add('emplazamientoDescripcion', Emplazamientos."Descripción");

        case UserTask.Priority of
            UserTask.Priority::Low:
                JsonTarea.Add('prioridad', 'Baja');
            UserTask.Priority::Normal:
                JsonTarea.Add('prioridad', 'Normal');
            UserTask.Priority::High:
                JsonTarea.Add('prioridad', 'Alta');
        end;


        // Fechas
        if UserTask."Start DateTime" <> 0DT then begin
            FechaInicio := DT2Date(UserTask."Start DateTime");
            HoraInicio := DT2Time(UserTask."Start DateTime");
            JsonTarea.Add('fechaInicio', Format(FechaInicio, 0, '<Year4>-<Month,2>-<Day,2>'));
            JsonTarea.Add('horaInicio', Format(HoraInicio, 0, '<Hours24,2>:<Minutes,2>:<Seconds,2>'));
        end;

        if UserTask."Due DateTime" <> 0DT then begin
            JsonTarea.Add('fechaVencimiento', Format(DT2Date(UserTask."Due DateTime"), 0, '<Year4>-<Month,2>-<Day,2>'));
        end;

        // Usuarios
        if not IsNullGuid(UserTask."Assigned To") then begin
            User.SetRange("User Security ID", UserTask."Assigned To");
            if User.FindFirst() then begin
                if User."Full Name" <> '' then
                    JsonTarea.Add('responsable', User."Full Name")
                else
                    JsonTarea.Add('responsable', User."User Name");
            end;
            UserGtask.SetRange("Id Usuario", UserTask."Assigned To");
            if UserGtask.FindFirst() then
                JsonTarea.Add('responsableIdGtask', UserGtask."Id Gtask");
        end;

        if not IsNullGuid(UserTask.Supervisor) then begin
            User.SetRange("User Security ID", UserTask.Supervisor);
            if User.FindFirst() then begin
                if User."Full Name" <> '' then
                    JsonTarea.Add('supervisor', User."Full Name")
                else
                    JsonTarea.Add('supervisor', User."User Name");
            end;
            UserGtask.SetRange("Id Usuario", UserTask.Supervisor);
            if UserGtask.FindFirst() then
                JsonTarea.Add('supervisorIdGtask', UserGtask."Id Gtask");
        end;

        JsonArray.Add(JsonTarea);
    end;


    /// <summary>
    /// Añade una tarea al array JSON de resultados incluyendo puntoX y puntoY del recurso/emplazamiento.
    /// </summary>
    internal procedure AgregarTareaUsuarioAlJson(var UserTask: Record "User Task"; var JsonArray: JsonArray)
    var
        JsonTarea: JsonObject;
        User: Record User;
        UserGtask: Record UsuariosGtask;
        Resource: Record Resource;
        Emplazamientos: Record Emplazamientos;
        FechaInicio: Date;
        HoraInicio: Time;
        Reserva: Record Reserva;
    begin
        Clear(JsonTarea);
        JsonTarea.Add('id', UserTask.ID);
        JsonTarea.Add('idQr', UserTask.IdQr);
        JsonTarea.Add('idTarea', UserTask.Id_Tarea);
        JsonTarea.Add('no', UserTask."No.");
        JsonTarea.Add('title', UserTask.Title);
        JsonTarea.Add('description', UserTask.GetDescription());
        JsonTarea.Add('categoria', UserTask."User Task Group Assigned To");
        JsonTarea.Add('departamento', UserTask.Departamento);
        JsonTarea.Add('servicio', UserTask.Servicio);
        JsonTarea.Add('estado', Format(UserTask.Estado));
        JsonTarea.Add('crearParte', UserTask.CrearParte);
        case UserTask.Priority of
            UserTask.Priority::Low:
                JsonTarea.Add('prioridad', 'Baja');
            UserTask.Priority::Normal:
                JsonTarea.Add('prioridad', 'Normal');
            UserTask.Priority::High:
                JsonTarea.Add('prioridad', 'Alta');
        end;

        if UserTask."Start DateTime" <> 0DT then begin
            FechaInicio := DT2Date(UserTask."Start DateTime");
            HoraInicio := DT2Time(UserTask."Start DateTime");
            JsonTarea.Add('fechaInicio', Format(FechaInicio, 0, '<Year4>-<Month,2>-<Day,2>'));
            JsonTarea.Add('horaInicio', Format(HoraInicio, 0, '<Hours24,2>:<Minutes,2>:<Seconds,2>'));
        end;
        if UserTask."Due DateTime" <> 0DT then
            JsonTarea.Add('fechaVencimiento', Format(DT2Date(UserTask."Due DateTime"), 0, '<Year4>-<Month,2>-<Day,2>'));

        if not IsNullGuid(UserTask."Assigned To") then begin
            User.SetRange("User Security ID", UserTask."Assigned To");
            if User.FindFirst() then begin
                if User."Full Name" <> '' then
                    JsonTarea.Add('responsable', User."Full Name")
                else
                    JsonTarea.Add('responsable', User."User Name");
            end;
            UserGtask.ChangeCompany('Malla Publicidad');
            UserGtask.SetRange("Id Usuario", UserTask."Assigned To");
            if UserGtask.FindFirst() then
                JsonTarea.Add('responsableIdGtask', UserGtask."Id Gtask");
        end;
        if UserTask.Resource <> '' then begin
            if Resource.Get(UserTask.Resource) then begin
                JsonTarea.Add('puntoX', Resource.PuntoX);
                JsonTarea.Add('puntoY', Resource.PuntoY);
                JsonTarea.Add('recurso', Resource."No.");
                JsonTarea.Add('recursoNombre', Resource.Name);
            end;
        end;

        // Coordenadas del recurso/emplazamiento (puntoX, puntoY)
        if UserTask.Id_record.TableNo = Database::Resource then begin
            if Resource.Get(UserTask.Id_record) then begin
                if not JsonTarea.Contains('puntoX') then
                    JsonTarea.Add('puntoX', Resource.PuntoX);
                if not JsonTarea.Contains('puntoY') then
                    JsonTarea.Add('puntoY', Resource.PuntoY);
                if not JsonTarea.Contains('recurso') then
                    JsonTarea.Add('recurso', Resource."No.");
                if not JsonTarea.Contains('recursoNombre') then
                    JsonTarea.Add('recursoNombre', Resource.Name);
            end;
        end;
        if UserTask.Id_record.TableNo = Database::Emplazamientos then begin
            Emplazamientos.Get(UserTask.Id_record);
            JsonTarea.Add('puntoX', Emplazamientos.PuntoX);
            JsonTarea.Add('puntoY', Emplazamientos.PuntoY);
            JsonTarea.Add('emplazamiento', Emplazamientos."Nº Emplazamiento");
            JsonTarea.Add('emplazamientoDescripcion', Emplazamientos."Descripción");
            JsonTarea.Add('recurso', Emplazamientos."Nº Emplazamiento");
            JsonTarea.Add('recursoNombre', Emplazamientos."Descripción");

        end;
        // si no es emplazamiento ni recurso, pero tiene reserrva, desde la reserva se puede obtener el recurso
        if UserTask.Id_record.TableNo = Database::Reserva then begin
            if Reserva.Get(UserTask.Reserva) then begin
                if Resource.Get(Reserva."Nº Recurso") then begin
                    JsonTarea.Add('puntoX', Resource.PuntoX);
                    JsonTarea.Add('puntoY', Resource.PuntoY);
                    JsonTarea.Add('recurso', Resource."No.");
                    JsonTarea.Add('recursoNombre', Resource.Name);
                end;
            end;
        end;


        JsonArray.Add(JsonTarea);
    end;



    internal procedure EnviaCorreo(
      "No.": Text;
      Descrpcion: Text;
      Adjunto: Boolean;
      Motivo: Text;
      Notificacion: Boolean;
      Asunto: Text;
      SendTo: Text;
      CC: Text;
      Lista: Text;
      BCC: Text; Nombre: Text; Eliminada: Boolean; IdTarea: Text; Incidencia: Boolean; HideDialog: Boolean)


    var
        Mail: Codeunit Mail;
        Body: Text;
        Customer: Record 18;
        BigText: Text;
        REmail: Record "Email Item" temporary;
        emilesc: Enum "Email Scenario";
        rInf: Record "Company Information";
        Funciones: Codeunit "Funciones Correo PDF";
        AttachmentStream: InStream;
        out: OutStream;
        Secuencia: Integer;
        ficheros: Record "Document Attachment";
        SalesHeader: Record "Sales Header";
        Recref: RecordRef;
        base64: Text;
        Cbase64: Codeunit "Base64 Convert";
        OutStream: OutStream;
        Tempblob: Codeunit "Temp Blob";
        Incidencias: Record Incidencias;
        Imagenes: Record "Imagenes Orden fijación";
    begin
        rInf.Get();

        If Notificacion Then begin
            BigText := Motivo;
        end else begin
            //Andres Serra Candela
            If StrPos(Nombre, ' ') > 0 then
                Nombre := CopyStr(Nombre, 1, Strpos(Nombre, ' ') - 1);
            if Time < 140000T then
                BigText := ('Buenos días ' + Nombre + ':')
            else if Time < 200000T then
                BigText := ('Buenas tardes ' + Nombre + ':')
            else
                BigText := ('Buenas noches ' + Nombre + ':');
            //BigText := ('Estimado:');
            BigText := BigText + '<br> </br>';
            BigText := BigText + '<br> </br>';
            if Eliminada then
                BigText := BigText + ('Se ha eliminado la Tarea: <b>' + Descrpcion + ' </b> ')
            else begin
                if Incidencia then
                    BigText := BigText + ('Se ha creado la Incidencia: <b>' + Descrpcion + ' </b> ')
                else
                    BigText := BigText + ('Se ha creado la Tarea: <b>' + Descrpcion + ' </b> ');
            end;
            //BigText := BigText + (', ha cambiado de estado a: <b>' + Format(Estado) + ' .</b>');
            if Motivo <> '' then
                BigText := BigText + ('<br> </br>' + 'Motivo: ' + Motivo);

            BigText := BigText + '<br> </br>';
        end;

        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Aprovechamos la ocasión para enviarte un cordial saludo');
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Atentamente');
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Dpto. Medios');
        BigText := BigText + '<br> </br>';

        BigText := BigText + (rInf.Name);
        //"Plaintext Formatted":=TRUE;
        // SendMsg.AppendBody(BigText);
        // CLEAR(BigText);
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        REmail.AddAttachment(Funciones.CargaPie(Base64), 'emailfoot.png');
        BigText := BigText + '<img src="data:image/png;base64,' + base64 + '" />';//"emailFoot.png" />';
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<font face="Franklin Gothic Book" sice=2 color=#A6A6A6>';
        BigText := BigText + ('<b>SI NO DESEA RECIBIR MAS INFORMACION, CONTESTE ESTE E-MAIL INDICANDOLO EXPRESAMENTE</b>');
        BigText := BigText + '</font>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<font face="Franklin Gothic Book" size=1 color=#A6A6A6>';
        BigText := BigText + ('En cumplimiento de lo establecido en el REGLAMENTO (UE) 2016/679, de 27 de abril de 2016, con plenos efectos desde el 25 de mayo de 2018, le recordamos que sus datos personales son');
        BigText := BigText + ('objeto de tratamiento por parte de MALLA S.A. Le informamos también que tiene la posibilidad de ejercer los derechos de acceso, rectificación, supresión, oposición, limitación del');
        BigText := BigText + (' tratamiento y portabilidad de sus datos, mediante comunicación escrita a la dirección de correo electrónico <a href="mailto:lopd@malla.es" rel="noreferrer" target="_blank" heap-ignore="true"><span style="color:blue">lopd@malla.es</span></a>, o bien, a nuestra dirección postal (' + rInf.Name + ')');
        BigText := BigText + (rInf.Address + '. ' + rInf."Post Code" + '. ' + rInf.City + '. España');
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Este correo y sus archivos asociados son privados y confidenciales y va dirigido exclusivamente a su destinatario. Si recibe este correo sin ser el destinatario del mismo, le rogamos proceda');
        BigText := BigText + (' a su eliminación y lo ponga en conocimiento del emisor. La difusión por cualquier medio del contenido de este correo podría ser sancionada conforme a lo previsto en las leyes españolas.');
        BigText := BigText + ('No se autoriza la utilización con fines comerciales o para su incorporación a ficheros automatizados de las direcciones del emisor o del destinatario');
        BigText := BigText + '</font>';
        //REmail.Subject := 'Pago contrato ' + NContrato;
        REmail.Subject := Asunto;
        REmail."Send To" := SendTo;
        If Lista <> '' then begin
            //Eliminar ; final
            If CopyStr(Lista, StrLen(Lista), 1) = ';' then
                Lista := CopyStr(Lista, 1, StrLen(Lista) - 1);
            If CC <> '' then
                CC := Lista + ';' + CC
            else
                CC := Lista;
        end;

        if CC <> '' then
            REmail."Send CC" := CC;
        if BCC <> '' then
            REmail."Send BCC" := BCC;
        REmail.SetBodyText(BigText);
        REmail."From Name" := UserId;
        If Adjunto then begin

            // If Contratostemp.FindFirst() then
            //     repeat
            if Incidencia then begin
                If not Incidencias.Get("No.") Then Incidencias.init();
                Imagenes.SetRange("Nº Orden", Incidencias."Nº Orden");
                Imagenes.SetRange("Es Incidencia", true);
                If Imagenes.FindSet() Then begin
                    repeat
                        base64 := ficheros.ToBase64StringOcr(Imagenes.Url);
                        Clear(Cbase64);
                        Tempblob.CreateOutStream(OutStream);
                        Cbase64.FromBase64(base64, OutStream);
                        Tempblob.CreateInStream(AttachmentStream);
                        REmail.AddAttachment(AttachmentStream, Imagenes.nombre);
                    until Imagenes.Next() = 0;
                end;
            end else begin
                ficheros.SetRange("Table ID", Database::"User Task");
                ficheros.SetRange("No.", "No.");
                If ficheros.FindLast() then
                    repeat
                        base64 := ficheros.ToBase64StringOcr(ficheros.url);
                        Clear(Cbase64);
                        Tempblob.CreateOutStream(OutStream);
                        Cbase64.FromBase64(base64, OutStream);
                        Tempblob.CreateInStream(AttachmentStream);
                        REmail.AddAttachment(AttachmentStream, ficheros."File Name" + '.' + ficheros."File Extension");
                    until ficheros.Next() = 0;
            end;
        end;
        if REmail.Send(HideDialog, emilesc::Gtasks) then begin

        end;
    end;


    internal procedure EnviaCorreoEmplazamiento(
         "No.": Text;
         Descrpcion: Text;
         Adjunto: Boolean;
         Motivo: Text;
         Notificacion: Boolean;
         Asunto: Text;
         SendTo: Text;
         CC: Text;
         Lista: Text;
         BCC: Text; Nombre: Text; Eliminada: Boolean; IdTarea: Text; Incidencia: Boolean; HideDialog: Boolean; RecId: RecordId)


    var
        Mail: Codeunit Mail;
        Body: Text;
        Customer: Record 18;
        BigText: Text;
        REmail: Record "Email Item" temporary;
        emilesc: Enum "Email Scenario";
        rInf: Record "Company Information";
        Funciones: Codeunit "Funciones Correo PDF";
        AttachmentStream: InStream;
        out: OutStream;
        Secuencia: Integer;
        ficheros: Record "Document Attachment";
        SalesHeader: Record "Sales Header";
        Recref: RecordRef;
        base64: Text;
        Cbase64: Codeunit "Base64 Convert";
        OutStream: OutStream;
        Tempblob: Codeunit "Temp Blob";
        Incidencias: Record Incidencias;
        Imagenes: Record "Imagenes Orden fijación";
        Emplazamientos: Record Emplazamientos;
    begin
        rInf.Get();
        if not Emplazamientos.Get(RecId) then Emplazamientos.Init();

        If Notificacion Then begin
            BigText := Motivo;
        end else begin
            //Andres Serra Candela
            If StrPos(Nombre, ' ') > 0 then
                Nombre := CopyStr(Nombre, 1, Strpos(Nombre, ' ') - 1);
            if Time < 140000T then
                BigText := ('Buenos días ' + Nombre + ':')
            else if Time < 200000T then
                BigText := ('Buenas tardes ' + Nombre + ':')
            else
                BigText := ('Buenas noches ' + Nombre + ':');
            //BigText := ('Estimado:');
            BigText := BigText + '<br> </br>';
            BigText := BigText + '<br> </br>';
            if Eliminada then
                BigText := BigText + ('Se ha eliminado la Tarea: <b>' + Descrpcion + ' </b> ')
            else begin
                if Incidencia then
                    BigText := BigText + ('Se ha creado la Incidencia: <b>' + Descrpcion + ' </b> ')
                else
                    BigText := BigText + ('Se ha creado la Tarea: <b>' + Descrpcion + ' </b> ');
            end;
            //BigText := BigText + (', ha cambiado de estado a: <b>' + Format(Estado) + ' .</b>');
            if Motivo <> '' then
                BigText := BigText + ('<br> </br>' + 'Motivo: ' + Motivo);

            BigText := BigText + '<br> </br>';
        end;

        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Aprovechamos la ocasión para enviarte un cordial saludo');
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Atentamente');
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Dpto. Medios');
        BigText := BigText + '<br> </br>';

        BigText := BigText + (rInf.Name);
        //"Plaintext Formatted":=TRUE;
        // SendMsg.AppendBody(BigText);
        // CLEAR(BigText);
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        REmail.AddAttachment(Funciones.CargaPie(Base64), 'emailfoot.png');
        BigText := BigText + '<img src="data:image/png;base64,' + base64 + '" />';//"emailFoot.png" />';
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<font face="Franklin Gothic Book" sice=2 color=#A6A6A6>';
        BigText := BigText + ('<b>SI NO DESEA RECIBIR MAS INFORMACION, CONTESTE ESTE E-MAIL INDICANDOLO EXPRESAMENTE</b>');
        BigText := BigText + '</font>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<font face="Franklin Gothic Book" size=1 color=#A6A6A6>';
        BigText := BigText + ('En cumplimiento de lo establecido en el REGLAMENTO (UE) 2016/679, de 27 de abril de 2016, con plenos efectos desde el 25 de mayo de 2018, le recordamos que sus datos personales son');
        BigText := BigText + ('objeto de tratamiento por parte de MALLA S.A. Le informamos también que tiene la posibilidad de ejercer los derechos de acceso, rectificación, supresión, oposición, limitación del');
        BigText := BigText + (' tratamiento y portabilidad de sus datos, mediante comunicación escrita a la dirección de correo electrónico <a href="mailto:lopd@malla.es" rel="noreferrer" target="_blank" heap-ignore="true"><span style="color:blue">lopd@malla.es</span></a>, o bien, a nuestra dirección postal (' + rInf.Name + ')');
        BigText := BigText + (rInf.Address + '. ' + rInf."Post Code" + '. ' + rInf.City + '. España');
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Este correo y sus archivos asociados son privados y confidenciales y va dirigido exclusivamente a su destinatario. Si recibe este correo sin ser el destinatario del mismo, le rogamos proceda');
        BigText := BigText + (' a su eliminación y lo ponga en conocimiento del emisor. La difusión por cualquier medio del contenido de este correo podría ser sancionada conforme a lo previsto en las leyes españolas.');
        BigText := BigText + ('No se autoriza la utilización con fines comerciales o para su incorporación a ficheros automatizados de las direcciones del emisor o del destinatario');
        BigText := BigText + '</font>';
        //REmail.Subject := 'Pago contrato ' + NContrato;
        REmail.Subject := Asunto;
        REmail."Send To" := SendTo;
        If Lista <> '' then begin
            //Eliminar ; final
            If CopyStr(Lista, StrLen(Lista), 1) = ';' then
                Lista := CopyStr(Lista, 1, StrLen(Lista) - 1);
            If CC <> '' then
                CC := Lista + ';' + CC
            else
                CC := Lista;
        end;

        if CC <> '' then
            REmail."Send CC" := CC;
        if BCC <> '' then
            REmail."Send BCC" := BCC;
        REmail.SetBodyText(BigText);
        REmail."From Name" := UserId;
        If Adjunto then begin

            // If Contratostemp.FindFirst() then
            //     repeat
            if Incidencia then begin
                If not Incidencias.Get("No.") Then Incidencias.init();
                Imagenes.SetRange("Nº Orden", Incidencias."Nº Orden");
                Imagenes.SetRange("Es Incidencia", true);
                If Imagenes.FindSet() Then begin
                    repeat
                        base64 := ficheros.ToBase64StringOcr(Imagenes.Url);
                        Clear(Cbase64);
                        Tempblob.CreateOutStream(OutStream);
                        Cbase64.FromBase64(base64, OutStream);
                        Tempblob.CreateInStream(AttachmentStream);
                        REmail.AddAttachment(AttachmentStream, Imagenes.nombre);
                    until Imagenes.Next() = 0;
                end;
            end else begin
                ficheros.SetRange("Table ID", Database::"User Task");
                ficheros.SetRange("No.", "No.");
                If ficheros.FindLast() then
                    repeat
                        base64 := ficheros.ToBase64StringOcr(ficheros.url);
                        Clear(Cbase64);
                        Tempblob.CreateOutStream(OutStream);
                        Cbase64.FromBase64(base64, OutStream);
                        Tempblob.CreateInStream(AttachmentStream);
                        REmail.AddAttachment(AttachmentStream, ficheros."File Name" + '.' + ficheros."File Extension");
                    until ficheros.Next() = 0;
            end;
        end;
        REmail.AddSourceDocument(Database::Emplazamientos, Emplazamientos.SystemId);
        if REmail.Send(HideDialog, emilesc::Emplazamientos) then begin

        end;
    end;


    local procedure GetSetDocattchmentParteTrabajo(Table: Integer; RecordId: RecordId)
    begin
        //TODO: Implementar
        // Para recuperar los documentos de Gtask
    end;


    internal procedure DepartamentosPorCategoria(Categoria: Code[20]; var DepartamentoResponsable: Text; var DepartamentoSupervisor: Text)
    var
        UserxbyCategory: Record "User Task Group Member";
    begin
        if DepartamentoResponsable = '' then
            DepartamentoResponsable := 'TALLER';
        if DepartamentoSupervisor = '' then
            DepartamentoSupervisor := 'TALLER';

        UserxbyCategory.SetRange("User Task Group Code", Categoria);
        UserxbyCategory.SetRange(Responsable, true);
        if UserxbyCategory.FindFirst() then
            DepartamentoResponsable := UserxbyCategory.Departamento;

        UserxbyCategory.Reset();
        UserxbyCategory.SetRange("User Task Group Code", Categoria);
        UserxbyCategory.SetRange(Supervisor, true);
        if UserxbyCategory.FindFirst() then
            DepartamentoSupervisor := UserxbyCategory.Departamento;
    end;

    internal procedure DevuelveSupervisoryResponsable(
       Var Responsable: Guid;
       var Supervisor: Guid;
       Departamento: Text;
       Servicio: Text;
       Categoria: Text;
       var EmailResponsabe: Text;
       var EmailSupervisor: Text;
       VAR User: Record "User";
       Var UserTask: Record "User Task"; var ListaCorreo: Text)
    var
        UserGtaskMalla: Record UsuariosGtask;
        UserxbyCategory: Record "User Task Group Member";
        UserTaskGroup: Record "User Task Group";

    begin
        UserGtaskMalla.ChangeCompany('Malla Publicidad');
        If not IsNullGuid(Responsable) then begin
            UserGtaskMalla.SetRange("Id Usuario", Responsable);
            If not UserGtaskMalla.FindFirst() then Error('Usuario %1 no encontrado en Gtask', Responsable);
        end;
        UserGtaskMalla.SetRange("Id Usuario", User."User Security Id");
        If not UserGtaskMalla.FindFirst() then Error('Usuario %1 no encontrado en Gtask', User."User Name");
        If IsnullGuid(Responsable) then begin
            //Primero mira en la propia empesa
            UserGtaskMalla.Reset();
            UserxbyCategory.ChangeCompany(CompanyName);
            UserxbyCategory.SetRange(Departamento, Departamento);
            UserxbyCategory.SetRange("User Task Group Code", Categoria);
            UserxbyCategory.SetRange(Responsable, true);
            UserxbyCategory.SetRange("Copiado en Mail", false);
            If UserxbyCategory.FindFirst() then begin
                Responsable := UserxbyCategory."User Security ID";

            end else begin
                UserxbyCategory.SetRange("Copiado en Mail");
                If UserxbyCategory.FindFirst() then begin
                    Responsable := UserxbyCategory."User Security ID";
                end else begin
                    UserGtaskMalla.SetRange(Departamento);
                    UserGtaskMalla.SetRange(Responsable, true);
                    If UserGtaskMalla.FindFirst() then
                        Responsable := UserGtaskMalla."Id Usuario";
                end;
            end;
            if IsNullGuid(Responsable) then begin
                UserGtaskMalla.Reset();
                UserxbyCategory.ChangeCompany('Malla Publicidad');
                UserxbyCategory.SetRange(Departamento, Departamento);
                UserxbyCategory.SetRange("User Task Group Code", Categoria);
                UserxbyCategory.SetRange(Responsable, true);
                UserxbyCategory.SetRange("Copiado en Mail", false);
                If UserxbyCategory.FindFirst() then begin
                    Responsable := UserxbyCategory."User Security ID";

                end else begin
                    UserxbyCategory.SetRange("Copiado en Mail");
                    If UserxbyCategory.FindFirst() then begin
                        Responsable := UserxbyCategory."User Security ID";
                    end else begin
                        UserGtaskMalla.SetRange(Departamento);
                        UserGtaskMalla.SetRange(Responsable, true);
                        If UserGtaskMalla.FindFirst() then
                            Responsable := UserGtaskMalla."Id Usuario";
                    end;
                end;
            end;
        end;
        UserxbyCategory.ChangeCompany(CompanyName);
        UserxbyCategory.SetRange(Departamento, Servicio);
        UserxbyCategory.SetRange("User Task Group Code", Categoria);
        UserxbyCategory.SetRange(Supervisor, true);
        UserxbyCategory.SetRange("Copiado en Mail", false);
        UserxbyCategory.SetRange(Responsable);
        If UserxbyCategory.FindFirst() then begin
            Supervisor := UserxbyCategory."User Security ID";

        end else begin
            UserxbyCategory.SetRange("Copiado en Mail");
            If UserxbyCategory.FindFirst() then begin
                Supervisor := UserxbyCategory."User Security ID";
            end else begin
                UserGtaskMalla.SetRange(Departamento);
                UserGtaskMalla.SetRange(Supervisor, true);
                UserGtaskMalla.SetRange(Responsable);
                If UserGtaskMalla.FindFirst() then
                    Supervisor := UserGtaskMalla."Id Usuario";
            end;
        end;
        if IsNullGuid(Supervisor) then begin
            UserxbyCategory.ChangeCompany('Malla Publicidad');
            UserxbyCategory.SetRange(Departamento, Servicio);
            UserxbyCategory.SetRange("User Task Group Code", Categoria);
            UserxbyCategory.SetRange(Supervisor, true);
            UserxbyCategory.SetRange("Copiado en Mail", false);
            UserxbyCategory.SetRange(Responsable);
            If UserxbyCategory.FindFirst() then begin
                Supervisor := UserxbyCategory."User Security ID";

            end else begin
                UserxbyCategory.SetRange("Copiado en Mail");
                If UserxbyCategory.FindFirst() then begin
                    Supervisor := UserxbyCategory."User Security ID";
                end else begin
                    UserGtaskMalla.SetRange(Departamento);
                    UserGtaskMalla.SetRange(Supervisor, true);
                    UserGtaskMalla.SetRange(Responsable);
                    If UserGtaskMalla.FindFirst() then
                        Supervisor := UserGtaskMalla."Id Usuario";
                end;
            end;
        end;
        User.SetRange("User Security ID", Supervisor);
        If User.FindFirst() then begin
            EmailSupervisor := User."Contact Email";
        end;
        User.SetRange("User Security ID", Responsable);
        If User.FindFirst() then begin
            EmailResponsabe := User."Contact Email";
        end;
        UserTASK.Validate(Servicio, Servicio);
        UserTASK.Validate(Departamento, Departamento);
        If not UserTaskGroup.Get(Categoria) then
            Error('No se ha encontrado la categoría %1 en Gtask', Categoria);
        UserxbyCategory.Reset();
        UserxbyCategory.SetRange("User Task Group Code", Categoria);
        UserxbyCategory.SetRange(Departamento, Departamento);
        UserxbyCategory.SetRange(Responsable, true);
        If not UserxbyCategory.FindFirst() then
            If IsNullGuid(Responsable) then
                Message('No se ha encontrado el usuario responsable ( el que se encarga de hacer la tarea ) para la categoría %1 en el Departamento %2', Categoria, Departamento);
        UserTask.Validate("Categoría", Categoria);
        UserTask."Assigned To" := Responsable;
        UserxbyCategory.Reset();
        UserxbyCategory.SetRange("User Task Group Code", Categoria);
        UserxbyCategory.SetRange(Supervisor, true);
        If not UserxbyCategory.FindFirst() then
            If IsNullGuid(Supervisor) then
                Message('No se ha encontrado el usuario supervisor  para la categoría %1 en el Departamento %2', Categoria, Servicio);
        UserTask."Supervisor" := Supervisor;
        // If not IsNullGuid(UserTask.Supervisor) then
        //     UserTask."Created By" := Supervisor
        // else
        if User."License Type" <> User."License Type"::"Full User" Then
            UserTask.Validate("Created By", UserSecurityId())
        else
            UserTask.Validate("Created By", User."User Security Id");
        // UserxbyCategory.Reset();
        // UserxbyCategory.SetRange(Departamento, Servicio);
        // UserxbyCategory.SetRange("User Task Group Code", Categoria);
        // UserxbyCategory.SetRange(Supervisor);
        // UserxbyCategory.SetRange(Responsable);
        // UserxbyCategory.SetRange("Copiado en Mail", true);
        // User.Reset();
        // If UserxbyCategory.FindFirst() then
        //     repeat
        //         User.SetRange("User Security ID", UserxbyCategory."User Security ID");
        //         if User.FindFirst() then
        //             if (User."Contact Email" <> '') And (User."Contact Email" <> EmailSupervisor) and (User."Contact Email" <> EmailResponsabe) then
        //                 ListaCorreo := ListaCorreo + User."Contact Email" + ';';
        //     until UserxbyCategory.Next() = 0;
        // UserxbyCategory.Reset();
        UserxbyCategory.SetRange(Departamento);
        UserxbyCategory.SetRange("User Task Group Code", Categoria);
        UserxbyCategory.SetRange(Responsable);
        UserxbyCategory.SetRange(Supervisor);
        UserxbyCategory.SetRange("Copiado en Mail", true);
        User.Reset();
        If UserxbyCategory.FindFirst() then
            repeat
                User.SetRange("User Security ID", UserxbyCategory."User Security ID");
                if User.FindFirst() then
                    if (User."Contact Email" <> '') and (User."Contact Email" <> EmailResponsabe) and (User."Contact Email" <> EmailSupervisor) then
                        AgregarCorreoSinDuplicar(ListaCorreo, User."Contact Email");
            until UserxbyCategory.Next() = 0;

    end;

    local procedure AgregarCorreoSinDuplicar(var ListaCorreo: Text; Correo: Text)
    var
        CorreoTxt: Text;
        ListaBusqueda: Text;
        Patron: Text;
    begin
        CorreoTxt := DelChr(Correo, '<>', ' ');
        if CorreoTxt = '' then
            exit;

        if ListaCorreo = '' then begin
            ListaCorreo := CorreoTxt + ';';
            exit;
        end;

        ListaBusqueda := ';' + LowerCase(ListaCorreo);
        Patron := ';' + LowerCase(CorreoTxt) + ';';
        if StrPos(ListaBusqueda, Patron) > 0 then
            exit;

        if CopyStr(ListaCorreo, StrLen(ListaCorreo), 1) <> ';' then
            ListaCorreo += ';';
        ListaCorreo += CorreoTxt + ';';
    end;

    internal procedure DevuelveCategoriaSupervisorResponsablePorZona(
       TipoTarea: Text;
       ZonaLimpieza: Integer;
       Var Responsable: Guid;
       var Supervisor: Guid;
       var Categoria: Text;
       var Departamento: Text;
       var Servicio: Text;
       var EmailResponsabe: Text;
       var EmailSupervisor: Text;
       VAR User: Record "User";
       Var UserTask: Record "User Task";
       var ListaCorreo: Text;
       RecRef: RecordRef)
    var
        ZonasLimpieza: Record "Zonas Limpieza";
    begin
        if ZonaLimpieza = 0 then
            Error('Indique la zona de limpieza.');
        if not ZonasLimpieza.Get(ZonaLimpieza) then
            Error('Zona de limpieza %1 no encontrada.', ZonaLimpieza);
        If TipoTarea <> ZonasLimpieza."Tipo Tarea" then
            Error('El tipo de tarea %1 no coincide con el tipo de tarea de la zona de limpieza %2. en la Zona de limpieza %3. en el Registro %4', TipoTarea, ZonasLimpieza."Tipo Tarea", ZonasLimpieza.Descripción, RecRef.RecordId);

        // Recoger todos los datos de la zona de limpieza
        Categoria := ZonasLimpieza."Tipo Tarea";
        Departamento := ZonasLimpieza.Departamento;
        Servicio := ZonasLimpieza.Servicio;
        Responsable := ZonasLimpieza.Responsable;
        Supervisor := ZonasLimpieza.Supervisor;

        if Categoria = '' then
            Error('No está definida la categoría en la zona de limpieza %1.', ZonasLimpieza.Descripción);
        if Departamento = '' then
            Error('No está definido el departamento en la zona de limpieza %1.', ZonasLimpieza.Descripción);
        if IsNullGuid(Responsable) then
            Error('No está definido el responsable en la zona de limpieza %1.', ZonasLimpieza.Descripción);
        if IsNullGuid(Supervisor) then
            Error('No está definido el supervisor en la zona de limpieza %1.', ZonasLimpieza.Descripción);

        // Obtener emails de responsable y supervisor
        User.SetRange("User Security ID", Supervisor);
        if User.FindFirst() then
            EmailSupervisor := User."Contact Email";
        User.SetRange("User Security ID", Responsable);
        if User.FindFirst() then
            EmailResponsabe := User."Contact Email";

        // Lista de correos en copia desde la zona
        ListaCorreo := ZonasLimpieza."Correos Copia";

        // Asignar valores al UserTask
        UserTask.Validate(Servicio, Servicio);
        UserTask.Validate(Departamento, Departamento);
        UserTask.Validate("Categoría", Categoria);
        UserTask."Assigned To" := Responsable;
        UserTask."Supervisor" := Supervisor;
        UserTask.Validate("Created By", UserSecurityId());
    end;

    internal procedure Email(
       UserTask: Record "User Task"; var EmailResponsable: Text; var EmailSupervisor: Text)
    var
        UserGtaskMalla: Record UsuariosGtask;
    begin
        UserGtaskMalla.ChangeCompany('Malla Publicidad');
        UserGtaskMalla.SetRange("Id Usuario", UserTask."Assigned To");
        If UserGtaskMalla.FindFirst() then begin
            EmailResponsable := UserGtaskMalla.Email;
        end;
        UserGtaskMalla.SetRange("Id Usuario", UserTask.Supervisor);
        If UserGtaskMalla.FindFirst() then begin
            EmailSupervisor := UserGtaskMalla.Email;
        end;

    end;


    procedure EnviaCorreoComercial(Asunto: Text; Var Contrato: Record "Sales Header"; SalesPersonCode: Code[20]; Adjunto: Boolean; Estado: Text; Base64Data: Text)
    var
        Mail: Codeunit Mail;
        Salesperson2: Record 13;
        Body: Text;
        Customer: Record 18;
        Empleados: Record Employee;
        BigText: Text;
        REmail: Record "Email Item" temporary;
        emilesc: Enum "Email Scenario";
        rInf: Record "Company Information";
        Funciones: Codeunit "Funciones Correo PDF";
        AttachmentStream: InStream;
        out: OutStream;
        Secuencia: Integer;
        ficheros: Record Ficheros;
        SalesHeader: Record "Sales Header";
        Recref: RecordRef;
        Base64Convert: Codeunit "Base64 Convert";
        Base64: Text;
        DocAtch: Record "Imagenes Orden fijación";
        Id: Integer;
        Url: Text;
        TempBlob: Codeunit "Temp Blob";
        Control: Codeunit "ControlProcesos";
    begin
        SalesHeader.SETRANGE("Document Type", SalesHeader."Document Type"::Order);
        SalesHeader.SETRANGE("No.", Contrato."No.");
        If Not SalesHeader.FINDFIRST Then SalesHeader.init;
        Salesperson2.Get(SalesPersonCode);
        Salesperson2.TestField("E-Mail");
        Empleados.ChangeCompany('Malla Publicidad');
        Empleados.SetRange("Salespers./Purch. Code", SalesPersonCode);
        if not Empleados.FindFirst then begin
            Empleados.Name := CopyStr(Salesperson2.Name, 1, StrPos(Salesperson2.Name, ' ') - 1);
        end;
        rInf.Get();

        if Time < 140000T then
            BigText := ('Buenos días, ')
        else if Time < 200000T then
            BigText := ('Buenas tardes, ')
        else
            BigText := ('Buenas noches, ');
        BigText += Empleados.Name + ':';
        BigText := BigText + '<br> </br>';
        Clear(TempBlob);
        If Adjunto then begin
            If Base64Data = '' Then begin
                Recref.GetTable(SalesHeader);
                TempBlob.CreateOutStream(Out);
                REPORT.SaveAs(Report::"Contrato", '', ReportFormat::Pdf, out, Recref);
                TempBlob.CreateInStream(AttachmentStream);
                Base64Data := Base64Convert.ToBase64(AttachmentStream);
#If CLEAN27
                Url := Control.FormBase64ToUrl(Base64Data, Contrato."No." + '.pdf', Id);
#else
                Url := DocAtch.FormBase64ToUrl(Base64Data, Contrato."No." + '.pdf', Id);
#endif

            end else
#If CLEAN27
                Url := Control.FormBase64ToUrl(Base64Data, Contrato."No." + '.pdf', Id);
#else
                Url := DocAtch.FormBase64ToUrl(Base64Data, Contrato."No." + '.pdf', Id);
#endif
            BigText := BigText + '<br> </br>';
            BigText := BigText + ('El Contrato nº. <b><a href="' + url + '">' + Contrato."No." + '</a></b>');
            BigText := BigText + (', ha cambiado de estado a: <b>' + (Estado) + ' .</b>');

        end else begin
            BigText := BigText + '<br> </br>';
            BigText := BigText + ('El Contrato nº. <b>' + Contrato."No." + '</b>');
            BigText := BigText + (', ha cambiado de estado a: <b>' + (Estado) + ' .</b>');
        end;
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Cliente: <b>' + Contrato."Sell-to Customer Name" + ' </b>');
        BigText := BigText + ('(' + Contrato."Posting Description" + ')');
        BigText := BigText + '<br> </br>';

        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Aprovechamos la ocasión para enviarte un cordial saludo');
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Atentamente');
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Dpto. Medios');
        BigText := BigText + '<br> </br>';

        BigText := BigText + (rInf.Name);
        //"Plaintext Formatted":=TRUE;
        // SendMsg.AppendBody(BigText);
        // CLEAR(BigText);
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        Funciones.CargaPie(Base64);
        BigText := BigText + '<img src="data:image/png;base64,' + base64 + '" />';//"emailFoot.png" />';
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<font face="Franklin Gothic Book" sice=2 color=#A6A6A6>';
        BigText := BigText + ('<b>SI NO DESEA RECIBIR MAS INFORMACION, CONTESTE ESTE E-MAIL INDICANDOLO EXPRESAMENTE</b>');
        BigText := BigText + '</font>';
        BigText := BigText + '<br> </br>';
        BigText := BigText + '<font face="Franklin Gothic Book" size=1 color=#A6A6A6>';
        BigText := BigText + ('En cumplimiento de lo establecido en el REGLAMENTO (UE) 2016/679, de 27 de abril de 2016, con plenos efectos desde el 25 de mayo de 2018, le recordamos que sus datos personales son');
        BigText := BigText + ('objeto de tratamiento por parte de MALLA S.A. Le informamos también que tiene la posibilidad de ejercer los derechos de acceso, rectificación, supresión, oposición, limitación del');
        BigText := BigText + (' tratamiento y portabilidad de sus datos, mediante comunicación escrita a la dirección de correo electrónico <a href="mailto:lopd@malla.es" rel="noreferrer" target="_blank" heap-ignore="true"><span style="color:blue">lopd@malla.es</span></a>, o bien, a nuestra dirección postal (' + rInf.Name + ')');
        BigText := BigText + (rInf.Address + '. ' + rInf."Post Code" + '. ' + rInf.City + '. España');
        BigText := BigText + '<br> </br>';
        BigText := BigText + ('Este correo y sus archivos asociados son privados y confidenciales y va dirigido exclusivamente a su destinatario. Si recibe este correo sin ser el destinatario del mismo, le rogamos proceda');
        BigText := BigText + (' a su eliminación y lo ponga en conocimiento del emisor. La difusión por cualquier medio del contenido de este correo podría ser sancionada conforme a lo previsto en las leyes españolas.');
        BigText := BigText + ('No se autoriza la utilización con fines comerciales o para su incorporación a ficheros automatizados de las direcciones del emisor o del destinatario');
        //REmail.Subject := 'Pago contrato ' + NContrato;
        BigText := BigText + '</font>';
        REmail.Subject := Asunto;
        REmail."Send To" := Salesperson2."E-Mail";
        if REmail."Send to" = 'croldan@malla.es' then begin
            if REmail."Send CC" = '' then
                REmail."Send CC" := 'rserra@malla.es'
            else
                REmail."Send CC" := REmail."Send CC" + ';rserra@malla.es';
        end;
        REmail."Send BCC" := 'andreuserra@malla.es';
        REmail.SetBodyText(BigText);
        REmail."From Name" := UserId;

        if REmail.Send(true, emilesc::Comercial) then begin

        end;
    end;

    /// <summary>
    /// Procesa imagen con LM Studio para extraer número de parada e incidencia
    /// LM Studio debe estar corriendo en http://192.168.10.253:1234
    /// </summary>
    /// <param name="ImageBase64">Imagen en formato base64</param>
    /// <returns>JSON con stop_number y description, o error</returns>
    procedure ProcessImageWithLMStudio(ImageBase64: Text): Text
    var
        HttpClient: HttpClient;
        HttpContent: HttpContent;
        HttpRequestMessage: HttpRequestMessage;
        HttpResponseMessage: HttpResponseMessage;
        HttpHeaders: HttpHeaders;
        RequestBody: Text;
        ResponseText: Text;
        JsonPayload: JsonObject;
        JsonMessages: JsonArray;
        JsonMessage: JsonObject;
        JsonContent: JsonArray;
        JsonTextContent: JsonObject;
        JsonImageContent: JsonObject;
        JsonImageUrl: JsonObject;
        JsonResponse: JsonObject;
        JsonChoices: JsonArray;
        JsonChoice: JsonObject;
        JsonMessageResponse: JsonObject;
        JsonCampo: JsonToken;
        StopNumber: Text;
        Description: Text;
        CleanBase64: Text;
        ImageFormat: Text;
        ResultJson: JsonObject;
        LMStudioUrl: Text;
        Prompt: Text;
        CommaPos: Integer;
    begin
        // Limpiar el base64 si viene como data URL
        CleanBase64 := ImageBase64;
        if CopyStr(CleanBase64, 1, 10) = 'data:image' then begin
            // Extraer el base64 puro
            CommaPos := StrPos(CleanBase64, ',');
            if CommaPos > 0 then
                CleanBase64 := CopyStr(CleanBase64, CommaPos + 1);
        end;

        // Detectar formato de imagen
        ImageFormat := 'jpeg';
        if CopyStr(ImageBase64, 1, 15) = 'data:image/png' then
            ImageFormat := 'png'
        else if CopyStr(ImageBase64, 1, 15) = 'data:image/jpg' then
            ImageFormat := 'jpeg'
        else if CopyStr(ImageBase64, 1, 16) = 'data:image/jpeg' then
            ImageFormat := 'jpeg';

        // URL de LM Studio
        LMStudioUrl := 'http://192.168.10.253:1234/v1/chat/completions';

        // Prompt para el modelo
        Prompt := 'En esta parada de autobús, me puedes indicar el número de parada que empieza por la letra P seguida de números , busca en toda la imagen, no confundir con el numero de linea que está en un cartel del color de la linea , y la descripción de la incidencia o pintada que ves en la imagen?. Devuelve un json, con Numero de parada, descripción de la incidencia, pasos seguidos y conclusión';

        // Construir el payload JSON
        Clear(JsonPayload);
        Clear(JsonMessages);
        Clear(JsonMessage);
        Clear(JsonContent);
        Clear(JsonTextContent);
        Clear(JsonImageContent);
        Clear(JsonImageUrl);

        // Crear el objeto de contenido de texto
        JsonTextContent.Add('type', 'text');
        JsonTextContent.Add('text', Prompt);
        JsonContent.Add(JsonTextContent);

        // Crear el objeto de contenido de imagen
        JsonImageUrl.Add('url', 'data:image/' + ImageFormat + ';base64,' + CleanBase64);
        JsonImageContent.Add('type', 'image_url');
        JsonImageContent.Add('image_url', JsonImageUrl);
        JsonContent.Add(JsonImageContent);

        // Crear el mensaje
        JsonMessage.Add('role', 'user');
        JsonMessage.Add('content', JsonContent);
        JsonMessages.Add(JsonMessage);

        // Crear el payload completo
        JsonPayload.Add('model', 'google/gemma-3-27b');
        JsonPayload.Add('messages', JsonMessages);
        JsonPayload.Add('temperature', 0.2);
        JsonPayload.Add('max_tokens', 800);

        // Convertir a texto
        JsonPayload.WriteTo(RequestBody);

        // Configurar el contenido HTTP
        HttpContent.WriteFrom(RequestBody);
        HttpContent.GetHeaders(HttpHeaders);
        HttpHeaders.Clear();
        HttpHeaders.Add('Content-Type', 'application/json');

        // Configurar la petición
        HttpRequestMessage.Method('POST');
        HttpRequestMessage.SetRequestUri(LMStudioUrl);
        HttpRequestMessage.Content(HttpContent);

        // Configurar timeout
        HttpClient.Timeout(180000); // 180 segundos en milisegundos

        // Enviar la petición
        if not HttpClient.Send(HttpRequestMessage, HttpResponseMessage) then begin
            ResultJson.Add('success', false);
            ResultJson.Add('error', 'No se puede conectar a LM Studio. Asegúrate de que LM Studio esté corriendo en http://192.168.10.253:1234');
            ResultJson.WriteTo(ResponseText);
            exit(ResponseText);
        end;

        // Leer la respuesta
        if not HttpResponseMessage.IsSuccessStatusCode() then begin
            HttpResponseMessage.Content().ReadAs(ResponseText);
            ResultJson.Add('success', false);
            if HttpResponseMessage.HttpStatusCode() = 404 then
                ResultJson.Add('error', 'LM Studio no tiene un modelo cargado. Por favor carga un modelo en LM Studio.')
            else
                ResultJson.Add('error', 'LM Studio respondió con código ' + Format(HttpResponseMessage.HttpStatusCode()) + ': ' + ResponseText);
            ResultJson.WriteTo(ResponseText);
            exit(ResponseText);
        end;

        HttpResponseMessage.Content().ReadAs(ResponseText);

        // Procesar la respuesta
        Clear(JsonResponse);
        if not JsonResponse.ReadFrom(ResponseText) then begin
            ResultJson.Add('success', false);
            ResultJson.Add('error', 'Error al parsear la respuesta de LM Studio');
            ResultJson.WriteTo(ResponseText);
            exit(ResponseText);
        end;

        // Extraer el contenido de la respuesta
        if JsonResponse.Get('choices', JsonCampo) then begin
            JsonChoices := JsonCampo.AsArray();
            if JsonChoices.Count() > 0 then begin
                JsonChoices.Get(0, JsonCampo);
                JsonChoice := JsonCampo.AsObject();
                if JsonChoice.Get('message', JsonCampo) then begin
                    JsonMessageResponse := JsonCampo.AsObject();
                    if JsonMessageResponse.Get('content', JsonCampo) then begin
                        ResponseText := JsonCampo.AsValue().AsText();
                    end;
                end;
            end;
        end;

        // Extraer JSON del bloque de código markdown si existe
        ResponseText := ExtractJsonFromMarkdown(ResponseText);

        // Extraer información de la respuesta
        StopNumber := ExtractStopNumber(ResponseText);
        Description := ExtractDescription(ResponseText);

        // Construir resultado
        Clear(ResultJson);
        ResultJson.Add('success', true);
        if StopNumber <> '' then
            ResultJson.Add('stop_number', StopNumber)
        else
            ResultJson.Add('stop_number', '');
        ResultJson.Add('description', Description);
        ResultJson.Add('raw_response', ResponseText);

        ResultJson.WriteTo(ResponseText);
        exit(ResponseText);
    end;

    local procedure ExtractJsonFromMarkdown(Content: Text): Text
    var
        StartPos: Integer;
        EndPos: Integer;
        JsonStart: Integer;
        JsonEnd: Integer;
    begin
        // Buscar bloque de código markdown con JSON
        StartPos := StrPos(Content, '```json');
        if StartPos = 0 then
            StartPos := StrPos(Content, '```');

        if StartPos > 0 then begin
            // Buscar el inicio del JSON (después de ```json o ```)
            JsonStart := StartPos;
            if CopyStr(Content, StartPos, 7) = '```json' then
                JsonStart := StartPos + 7
            else if CopyStr(Content, StartPos, 3) = '```' then
                JsonStart := StartPos + 3;

            // Buscar el inicio real del JSON (primer '{')
            while (JsonStart <= StrLen(Content)) and (Content[JsonStart] <> '{') do
                JsonStart += 1;

            if JsonStart > StrLen(Content) then
                exit(Content);

            // Buscar el final del bloque (```)
            EndPos := StrPos(CopyStr(Content, JsonStart), '```');
            if EndPos > 0 then begin
                // Buscar el último '}' antes del ```
                JsonEnd := JsonStart + EndPos - 2;
                while (JsonEnd >= JsonStart) and (Content[JsonEnd] <> '}') do
                    JsonEnd -= 1;
                JsonEnd += 1;
            end else
                JsonEnd := StrLen(Content);

            // Extraer el JSON
            if JsonEnd > JsonStart then
                exit(CopyStr(Content, JsonStart, JsonEnd - JsonStart + 1));
        end;

        // Si no hay bloque de código, devolver el contenido original
        exit(Content);
    end;

    local procedure ExtractStopNumber(ResponseText: Text): Text
    var
        JsonResponse: JsonObject;
        JsonCampo: JsonToken;
        StopNumber: Text;
        PCodeMatch: Text;
        StartPos: Integer;
        EndPos: Integer;
    begin
        // Primero intentar extraer del JSON si existe
        if JsonResponse.ReadFrom(ResponseText) then begin
            if JsonResponse.Get('stop_number', JsonCampo) then begin
                StopNumber := JsonCampo.AsValue().AsText();
                if (StopNumber <> '') and (StopNumber <> 'null') and (StopNumber <> 'None') then
                    exit(StopNumber);
            end;
            if JsonResponse.Get('Numero de parada', JsonCampo) then begin
                StopNumber := JsonCampo.AsValue().AsText();
                if (StopNumber <> '') and (StopNumber <> 'null') and (StopNumber <> 'None') then
                    exit(StopNumber);
            end;
        end;

        // Buscar código P seguido de números en el texto
        StartPos := StrPos(ResponseText, 'P');
        if StartPos > 0 then begin
            // Buscar el número después de la P
            EndPos := StartPos + 1;
            while (EndPos <= StrLen(ResponseText)) and (ResponseText[EndPos] in ['0' .. '9']) do
                EndPos += 1;
            if EndPos > StartPos + 1 then begin
                PCodeMatch := CopyStr(ResponseText, StartPos, EndPos - StartPos);
                if StrLen(PCodeMatch) >= 4 then // P + al menos 3 dígitos
                    exit(PCodeMatch);
            end;
        end;

        exit('');
    end;

    local procedure ExtractDescription(ResponseText: Text): Text
    var
        JsonResponse: JsonObject;
        JsonCampo: JsonToken;
        Description: Text;
        StartPos: Integer;
        EndPos: Integer;
    begin
        // Primero intentar extraer del JSON si existe
        if JsonResponse.ReadFrom(ResponseText) then begin
            // Buscar diferentes variantes del campo de descripción
            // Prioridad: "descripción de la incidencia" > "descripcion de la incidencia" > "description" > "descripción" > "descripcion"
            if JsonResponse.Get('descripción de la incidencia', JsonCampo) then begin
                Description := JsonCampo.AsValue().AsText();
                if (Description <> '') and (Description <> 'null') and (Description <> 'None') and (Description <> 'Sin incidencia visible') then
                    exit(Description);
            end;
            if JsonResponse.Get('descripcion de la incidencia', JsonCampo) then begin
                Description := JsonCampo.AsValue().AsText();
                if (Description <> '') and (Description <> 'null') and (Description <> 'None') and (Description <> 'Sin incidencia visible') then
                    exit(Description);
            end;
            if JsonResponse.Get('description', JsonCampo) then begin
                Description := JsonCampo.AsValue().AsText();
                if (Description <> '') and (Description <> 'null') and (Description <> 'None') and (Description <> 'Sin incidencia visible') then
                    exit(Description);
            end;
            if JsonResponse.Get('descripción', JsonCampo) then begin
                Description := JsonCampo.AsValue().AsText();
                if (Description <> '') and (Description <> 'null') and (Description <> 'None') and (Description <> 'Sin incidencia visible') then
                    exit(Description);
            end;
            if JsonResponse.Get('descripcion', JsonCampo) then begin
                Description := JsonCampo.AsValue().AsText();
                if (Description <> '') and (Description <> 'null') and (Description <> 'None') and (Description <> 'Sin incidencia visible') then
                    exit(Description);
            end;
        end;

        // Buscar descripción en el texto (buscar después de "descripción")
        StartPos := StrPos(ResponseText, 'descripción');
        if StartPos = 0 then
            StartPos := StrPos(ResponseText, 'description');
        if StartPos > 0 then begin
            // Buscar el valor después de los dos puntos (buscar desde StartPos)
            StartPos := StrPos(CopyStr(ResponseText, StartPos), ':');
            if StartPos > 0 then
                StartPos := StartPos + StrPos(ResponseText, 'descripción') - 1;
            if StartPos = 0 then begin
                StartPos := StrPos(ResponseText, 'description');
                if StartPos > 0 then begin
                    StartPos := StrPos(CopyStr(ResponseText, StartPos), ':');
                    if StartPos > 0 then
                        StartPos := StartPos + StrPos(ResponseText, 'description') - 1;
                end;
            end;
            if StartPos > 0 then begin
                StartPos += 1;
                // Saltar espacios
                while (StartPos <= StrLen(ResponseText)) and (ResponseText[StartPos] = ' ') do
                    StartPos += 1;
                // Buscar hasta el final o hasta una comilla
                EndPos := StartPos;
                while (EndPos <= StrLen(ResponseText)) and (ResponseText[EndPos] <> '"') and (ResponseText[EndPos] <> '}') do
                    EndPos += 1;
                if EndPos > StartPos then begin
                    Description := CopyStr(ResponseText, StartPos, EndPos - StartPos);
                    Description := DelChr(Description, '<>', ' "');
                    if Description <> '' then
                        exit(Description);
                end;
            end;
        end;

        exit('Sin incidencia visible');
    end;

    internal procedure ParseFechaFromJson(FechaTexto: Text): DateTime
    var
        Anio: Integer;
        Mes: Integer;
        Dia: Integer;
        Hora: Integer;
        Minuto: Integer;
        Segundo: Integer;
        FechaDate: Date;
        FechaTime: Time;
        PosGuion1: Integer;
        PosGuion2: Integer;
        PosT: Integer;
        PosDosPuntos1: Integer;
        PosDosPuntos2: Integer;
        FechaPart: Text;
        HoraPart: Text;
        TimeString: Text;
        DateTime: DateTime;
    begin
        If Evaluate(DateTime, FechaTexto) then
            exit(DateTime);
        // Formato puede ser: "2025-11-11" o "2025-11-11T23:00:00Z"
        FechaTexto := DelChr(FechaTexto, '<>', ' "');

        // Buscar si tiene hora (formato ISO con T)
        PosT := StrPos(FechaTexto, 'T');
        if PosT > 0 then begin
            // Tiene hora: "2025-11-11T23:00:00Z"
            FechaPart := CopyStr(FechaTexto, 1, PosT - 1);
            HoraPart := CopyStr(FechaTexto, PosT + 1);
            // Quitar la Z del final si existe
            if CopyStr(HoraPart, StrLen(HoraPart)) = 'Z' then
                HoraPart := CopyStr(HoraPart, 1, StrLen(HoraPart) - 1);
        end else begin
            // Solo fecha: "2025-11-11"
            FechaPart := FechaTexto;
            HoraPart := '';
        end;

        // Parsear la fecha (formato: AAAA-MM-DD)
        PosGuion1 := StrPos(FechaPart, '-');
        if PosGuion1 = 0 then
            exit(CurrentDateTime());

        // Extraer año
        if not Evaluate(Anio, CopyStr(FechaPart, 1, PosGuion1 - 1)) then
            exit(CurrentDateTime());

        PosGuion2 := StrPos(CopyStr(FechaPart, PosGuion1 + 1), '-');
        if PosGuion2 = 0 then
            exit(CurrentDateTime());

        // Extraer mes
        if not Evaluate(Mes, CopyStr(FechaPart, PosGuion1 + 1, PosGuion2 - 1)) then
            exit(CurrentDateTime());

        // Extraer día
        if not Evaluate(Dia, CopyStr(FechaPart, PosGuion1 + PosGuion2 + 1)) then
            exit(CurrentDateTime());

        // Crear la fecha
        FechaDate := DMY2Date(Dia, Mes, Anio);

        // Parsear la hora si existe (formato: HH:MM:SS)
        if HoraPart <> '' then begin
            // Dividir la hora por los dos puntos
            // Formato esperado: HH:MM:SS o HH:MM
            PosDosPuntos1 := StrPos(HoraPart, ':');
            if PosDosPuntos1 > 0 then begin
                // Extraer hora (antes del primer :)
                // Parsear manualmente para evitar problemas con "08"
                TimeString := CopyStr(HoraPart, 1, PosDosPuntos1 - 1);
                TimeString := DelChr(TimeString, '<>', ' ');
                // Convertir manualmente para evitar problemas con números que empiezan con 0
                if StrLen(TimeString) = 2 then begin
                    // Formato HH, parsear cada dígito
                    if (TimeString[1] >= '0') and (TimeString[1] <= '9') and
                       (TimeString[2] >= '0') and (TimeString[2] <= '9') then
                        Hora := (TimeString[1] - '0') * 10 + (TimeString[2] - '0')
                    else
                        if not Evaluate(Hora, TimeString) then
                            Hora := 0;
                end else
                    if not Evaluate(Hora, TimeString) then
                        Hora := 0;

                // Buscar el segundo dos puntos (después del primer :)
                PosDosPuntos2 := StrPos(CopyStr(HoraPart, PosDosPuntos1 + 1), ':');
                if PosDosPuntos2 > 0 then begin
                    // Hay segundo dos puntos, extraer minuto y segundo
                    // Minuto está entre PosDosPuntos1+1 y PosDosPuntos1+PosDosPuntos2
                    TimeString := CopyStr(HoraPart, PosDosPuntos1 + 1, PosDosPuntos2 - 1);
                    TimeString := DelChr(TimeString, '<>', ' ');
                    if not Evaluate(Minuto, TimeString) then
                        Minuto := 0;

                    // Segundo está después de PosDosPuntos1+PosDosPuntos2+1
                    TimeString := CopyStr(HoraPart, PosDosPuntos1 + PosDosPuntos2 + 1);
                    TimeString := DelChr(TimeString, '<>', ' ');
                    if not Evaluate(Segundo, TimeString) then
                        Segundo := 0;
                end else begin
                    // Solo hay un dos puntos, solo hora y minuto
                    TimeString := CopyStr(HoraPart, PosDosPuntos1 + 1);
                    TimeString := DelChr(TimeString, '<>', ' ');
                    if not Evaluate(Minuto, TimeString) then
                        Minuto := 0;
                    Segundo := 0;
                end;
            end else begin
                Hora := 0;
                Minuto := 0;
                Segundo := 0;
            end;

            // Crear Time usando formato HHMMSST (ej: 080000T)
            // Formatear como string HHMMSST con padding de ceros
            if Hora < 10 then
                TimeString := '0' + Format(Hora)
            else
                TimeString := Format(Hora);

            if Minuto < 10 then
                TimeString := TimeString + '0' + Format(Minuto)
            else
                TimeString := TimeString + Format(Minuto);

            if Segundo < 10 then
                TimeString := TimeString + '0' + Format(Segundo)
            else
                TimeString := TimeString + Format(Segundo);

            //TimeString := TimeString + 'T';

            Evaluate(FechaTime, TimeString);
            //    FechaTime := 0T;
        end else
            FechaTime := 0T;

        exit(CreateDateTime(FechaDate, FechaTime));
    end;

    internal procedure UpdateTaskGtaskBak(Id_Tarea: Text[250]; ID: Integer)
    var
        Ficheros: Record Ficheros;
        Secuencia: Integer;
    begin
        ficheros.Reset();
        if ficheros.FindLast() then Secuencia := ficheros.Secuencia + 1 else Secuencia := 1;
        ficheros.Init();
        ficheros.Secuencia := Secuencia;
        ficheros."Nombre fichero" := Id_Tarea;
        ficheros."Incoming Entry No." := ID;
        ficheros.Proceso := 'UPDATEGTASK';
        repeat
            ficheros.Secuencia := Secuencia;
            Secuencia += 1;
        Until ficheros.Insert();
    end;

    internal procedure ProcesarZonaLimpiezaParada(var JsonTarea: JsonObject; var Emplazamientos: Record "Emplazamientos"; var JsonErrores: JsonArray): Boolean
    var
        JsonCampo: JsonToken;
        JsonError: JsonObject;
        IdParada: Code[20];
        ZonaLimpieza: Text;
        ZonasLimpieza: Record "Zonas Limpieza";
        Id: Integer;
    begin
        if not JsonTarea.Get('id', JsonCampo) then begin
            Clear(JsonError);
            JsonError.Add('mensaje', 'Falta el campo id');
            JsonErrores.Add(JsonError);
            exit(false);
        end;
        IdParada := CopyStr(JsonCampo.AsValue().AsText(), 1, MaxStrLen(IdParada));
        if IdParada = '' then begin
            Clear(JsonError);
            JsonError.Add('mensaje', 'El campo id está vacío');
            JsonErrores.Add(JsonError);
            exit(false);
        end;

        if not JsonTarea.Get('zonaLimpieza', JsonCampo) then begin
            Clear(JsonError);
            JsonError.Add('id', IdParada);
            JsonError.Add('mensaje', 'Falta el campo zonaLimpieza');
            JsonErrores.Add(JsonError);
            exit(false);
        end;
        // if not Evaluate(ZonaLimpieza, JsonCampo.AsValue().AsText()) then begin
        //     Clear(JsonError);
        //     JsonError.Add('id', IdParada);
        //     JsonError.Add('mensaje', 'zonaLimpieza debe ser un número entero');
        //     JsonErrores.Add(JsonError);
        //     exit(false);
        // end;

        if not Emplazamientos.Get(Emplazamientos."Tipo Emplazamiento"::Opis, IdParada) then begin
            Clear(JsonError);
            JsonError.Add('id', IdParada);
            JsonError.Add('mensaje', 'Parada no encontrada');
            JsonErrores.Add(JsonError);
            exit(false);
        end;
        ZonasLimpieza.SetRange("Descripción", ZonaLimpieza);
        if not ZonasLimpieza.FindFirst() then begin
            ZonasLimpieza.reset;
            If ZonasLimpieza.findlast then Id := ZonasLimpieza.Id;
            ZonasLimpieza.Init;
            ZonasLimpieza.Id := Id + 1;
            ZonasLimpieza.Validate("Descripción", ZonaLimpieza);
            ZonasLimpieza.Insert;
        end;
        Emplazamientos.Validate("Zona Limpieza", ZonasLimpieza.Id);
        Emplazamientos.Modify(true);
        exit(true);
    end;

    internal procedure GetRecursoNo(var Doc: Record "Document Attachment"; Empresa: Text): Text
    var
        DocumentAttachment: Record "Document Attachment";
        Reserva: Record Reserva;
    begin
        If Doc."Table ID" in [Database::"User Task", Database::job] then begin
            if Empresa <> '' then
                DocumentAttachment.ChangeCompany(Empresa);
            DocumentAttachment.SetRange("Table ID", Database::"Orden fijación");
            DocumentAttachment.SetRange("No.", Doc."No.");
            DocumentAttachment.SetRange("File Name", Doc."File Name");
            if DocumentAttachment.FindFirst() then begin
                if Empresa <> '' then
                    Reserva.ChangeCompany(Empresa);
                if Reserva.Get(DocumentAttachment."Line No.") then
                    exit(Reserva."Nº Recurso");
            end;

        end;
        exit('');

    end;

    /// <summary>
    /// Crea tareas de limpieza parada a parada. Para cada parada con zona de limpieza:
    /// - Si tiene alguna tarea no finalizada (Pendiente o En Proceso), no se crea nada.
    /// - Si no tiene ninguna tarea pendiente, se crea la próxima según la periodicidad de su zona.
    /// Pensado para ejecutarse cada día de madrugada desde la cola de trabajos.
    /// </summary>
    /// <returns>Número de tareas de limpieza creadas.</returns>
    procedure CrearTareasLimpiezaTodasParadasSemana(): Integer
    var
        ZonasLimpieza: Record "Zonas Limpieza";
        Emplazamientos: Record Emplazamientos;
        UserTask: Record "User Task";
        RecRef: RecordRef;
        ProximoDiaLimpieza: Date;
        ContadorTareas: Integer;
        Descripcion: Text;
        saltarPorTareaPendiente: Boolean;
    begin
        Emplazamientos.SetFilter("Zona Limpieza", '<>%1', 0);
        Emplazamientos.SetFilter(Estado, '<>%1', Emplazamientos.Estado::Baja);
        if not Emplazamientos.FindSet() then
            exit(0);

        repeat
            saltarPorTareaPendiente := false;
            // ¿Tiene esta parada alguna tarea no finalizada?
            UserTask.Reset();
            UserTask.SetRange(Id_record, Emplazamientos.RecordId);
            UserTask.SetFilter(Estado, '%1|%2', UserTask.Estado::Pendiente, UserTask.Estado::"En Proceso");
            if UserTask.FindFirst() then
                Repeat
                    if ZonasLimpieza.Get(UserTask.ZonaLimpieza) then
                        If ZonasLimpieza."Tipo Tarea" = 'LIMPIEZA' then begin
                            saltarPorTareaPendiente := true;
                        end;

                until UserTask.Next() = 0;
            if saltarPorTareaPendiente then
                continue;
            // Obtener zona y comprobar que esté configurada para limpieza
            if not ZonasLimpieza.Get(Emplazamientos."Zona Limpieza") then
                continue;
            if (ZonasLimpieza."Tipo Tarea" <> 'LIMPIEZA') then
                continue;
            if IsNullGuid(ZonasLimpieza.Responsable) then
                continue;

            // Próximo día de limpieza para esta zona
            ProximoDiaLimpieza := UserTask.CalcularProximoDiaLimpieza(ZonasLimpieza, WorkDate());
            if ProximoDiaLimpieza = 0D then
                continue;

            RecRef.GetTable(Emplazamientos);
            Descripcion := 'Tarea de ' + LowerCase(ZonasLimpieza."Tipo Tarea") + ' para la Parada ' + Emplazamientos."Nº Emplazamiento" +
                ' - ' + Emplazamientos."Descripción" + ' en la zona de limpieza ' + ZonasLimpieza."Descripción" + ' - ' + ZonasLimpieza."Descripción Detallada";
            if Gtask.CrearTareaLimpieza(ZonasLimpieza."Tipo Tarea", RecRef, ZonasLimpieza."Tipo Tarea" + ' Parada ' + Emplazamientos."Nº Emplazamiento",
                Emplazamientos."Zona Limpieza", Descripcion, false, '', ProximoDiaLimpieza, true, 0) then
                ContadorTareas += 1;
        until Emplazamientos.Next() = 0;
        Emplazamientos.Reset();
        Emplazamientos.SetFilter("Zona Revisión", '<>%1', 0);
        Emplazamientos.SetFilter(Estado, '<>%1', Emplazamientos.Estado::Baja);
        if not Emplazamientos.FindSet() then
            exit(0);

        repeat
            // ¿Tiene esta parada alguna tarea no finalizada?
            saltarPorTareaPendiente := false;
            UserTask.Reset();
            UserTask.SetRange(Id_record, Emplazamientos.RecordId);
            UserTask.SetFilter(Estado, '%1|%2', UserTask.Estado::Pendiente, UserTask.Estado::"En Proceso");
            if UserTask.FindFirst() then
                Repeat
                    if ZonasLimpieza.Get(UserTask.ZonaLimpieza) then
                        If ZonasLimpieza."Tipo Tarea" = 'REVISION' then begin
                            saltarPorTareaPendiente := true;
                        end;
                    continue; // Ya tiene tarea pendiente, no crear nada
                until UserTask.Next() = 0;
            if saltarPorTareaPendiente then
                continue;

            // Obtener zona y comprobar que esté configurada para revisión
            if not ZonasLimpieza.Get(Emplazamientos."Zona Revisión") then
                continue;
            if (ZonasLimpieza."Tipo Tarea" <> 'REVISION') then
                continue;
            if IsNullGuid(ZonasLimpieza.Responsable) then
                continue;

            // Próximo día de limpieza para esta zona
            ProximoDiaLimpieza := UserTask.CalcularProximoDiaLimpieza(ZonasLimpieza, WorkDate());
            if ProximoDiaLimpieza = 0D then
                continue;

            RecRef.GetTable(Emplazamientos);
            Descripcion := 'Tarea de ' + LowerCase(ZonasLimpieza."Tipo Tarea") + ' para la Parada ' + Emplazamientos."Nº Emplazamiento" +
                ' - ' + Emplazamientos."Descripción" + ' en la zona de revisión ' + ZonasLimpieza."Descripción" + ' - ' + ZonasLimpieza."Descripción Detallada";
            if Gtask.CrearTareaLimpieza(ZonasLimpieza."Tipo Tarea", RecRef, ZonasLimpieza."Tipo Tarea" + ' Parada ' + Emplazamientos."Nº Emplazamiento",
                Emplazamientos."Zona Revisión", Descripcion, false, '', ProximoDiaLimpieza, true, 0) then
                ContadorTareas += 1;
        until Emplazamientos.Next() = 0;


        exit(ContadorTareas);
    end;



    /// <summary>
    /// Igual que el envío simple, pero registra la respuesta en "Mensaje WhatsApp" y actualiza Incidencias."Id Mensaje WA" si el origen es una incidencia.
    /// </summary>
    internal procedure EnviarMetaWhatsAppIncidenciaEmt(TelefonoDestino: Text; Mensaje: Text; UsuarioDesdePost: Text; AppEmisora: Text; ContextOrigen: RecordId; IdUsuarioBC: Guid; IdMensajeOriginalWa: Text; NombreParametroPlantillaCuerpo: Text): Boolean
    var
        CuerpoRespuesta: Text;
    begin
        if not HttpPostMetaWhatsApp(TelefonoDestino, Mensaje, UsuarioDesdePost, AppEmisora, NombreParametroPlantillaCuerpo, ContextOrigen, CuerpoRespuesta) then
            exit(false); // TryFunction devolvió error
        if (ContextOrigen.TableNo <> 0) and (CuerpoRespuesta <> '') then
            RegistrarMensajeWhatsAppDesdeRespuesta(CuerpoRespuesta, IdMensajeOriginalWa, IdUsuarioBC, ContextOrigen, Mensaje, TelefonoDestino);
        exit(true);
    end;

    local procedure HttpPostMetaWhatsApp(TelefonoDestino: Text; Mensaje: Text; UsuarioDesdePost: Text; AppEmisora: Text; NombreParametroPlantillaCuerpo: Text; IdRegistro: RecordId; var ResponseBody: Text): boolean
    var
        HttpClient: HttpClient;
        HttpContent: HttpContent;
        HttpRequestMessage: HttpRequestMessage;
        HttpResponseMessage: HttpResponseMessage;
        HttpHeaders: HttpHeaders;
        JsonBody: JsonObject;
        RequestBody: Text;
        MetaUrl: Text;
        NombreTxt: Text;
        TabNo: Integer;
        Incidencias: Record Incidencias;
        UserTask: Record "User Task";
        Job: Record Job;

    begin
        Clear(ResponseBody);
        MetaUrl := 'https://meta.malla.es/enviar';
        if TelefonoDestino = '' then
            Error('Teléfono destino vacío.');
        Clear(JsonBody);
        JsonBody.Add('TelefonoDestino', TelefonoDestino);
        JsonBody.Add('Mensaje', Mensaje);
        JsonBody.Add('AppEmisora', AppEmisora);
        JsonBody.Add('Usuario', UsuarioDesdePost);
        JsonBody.Add('Empresa', 'Malla');
        JsonBody.Add('PreviewUrl', true);
        NombreTxt := CopyStr(NombreParametroPlantillaCuerpo, 1, 1024);
        if NombreTxt <> '' then
            JsonBody.Add('NombreOperario', NombreTxt);
        TabNo := IdRegistro.TableNo;
        if TabNo <> 0 then begin
            JsonBody.Add('IdTabla', TabNo);
        end;
        case TabNo of
            Database::Incidencias:
                begin
                    Incidencias.Get(IdRegistro);
                    JsonBody.Add('IdRegistro', Incidencias."No.");
                end;

            Database::"User Task":
                begin
                    UserTask.Get(IdRegistro);
                    JsonBody.Add('IdRegistro', UserTask.Id);
                end;
            Database::Job:
                begin
                    Job.Get(IdRegistro);
                    JsonBody.Add('IdRegistro', Job."No.");
                end;
        end;
        JsonBody.WriteTo(RequestBody);

        HttpContent.WriteFrom(RequestBody);
        HttpContent.GetHeaders(HttpHeaders);
        HttpHeaders.Clear();
        HttpHeaders.Add('Content-Type', 'application/json');
        HttpRequestMessage.Method('POST');
        HttpRequestMessage.SetRequestUri(MetaUrl);
        HttpRequestMessage.Content(HttpContent);
        HttpClient.Timeout(30000);
        If HttpClient.Send(HttpRequestMessage, HttpResponseMessage) Then
            HttpResponseMessage.Content().ReadAs(ResponseBody)
        else begin
            ResponseBody := 'No se pudo enviar la petición HTTP a meta.malla.es.';
            exit(false);
        end;
        exit(true);
    end;

    local procedure ExtraerWamIdMetaMessages(ResponseJson: Text): Text
    var
        JRoot: JsonObject;
        T: JsonToken;
        MetaObj: JsonObject;
        Arr: JsonArray;
        MsgTok: JsonToken;
        MsgObj: JsonObject;
    begin
        if ResponseJson = '' then
            exit('');
        if not JRoot.ReadFrom(ResponseJson) then
            exit('');
        if not JRoot.Get('meta', T) then
            exit('');
        if not T.IsObject() then
            exit('');
        MetaObj := T.AsObject();
        if not MetaObj.Get('messages', T) then
            exit('');
        if not T.IsArray() then
            exit('');
        Arr := T.AsArray();
        foreach MsgTok in Arr do begin
            if MsgTok.IsObject() then begin
                MsgObj := MsgTok.AsObject();
                if MsgObj.Get('id', T) then
                    if T.IsValue() then
                        exit(CopyStr(T.AsValue().AsText(), 1, 200));
            end;
        end;
        exit('');
    end;

    local procedure TryExtraerTextoDesdeRespuestaMeta(ResponseJson: Text): Text
    var
        JRoot: JsonObject;
        T: JsonToken;
        MetaObj: JsonObject;
        Arr: JsonArray;
        MsgTok: JsonToken;
        MsgObj: JsonObject;
        TextObj: JsonObject;
    begin
        if ResponseJson = '' then
            exit('');
        if not JRoot.ReadFrom(ResponseJson) then
            exit('');
        if not JRoot.Get('meta', T) or not T.IsObject() then
            exit('');
        MetaObj := T.AsObject();
        if not MetaObj.Get('messages', T) or not T.IsArray() then
            exit('');
        Arr := T.AsArray();
        if Arr.Count() = 0 then
            exit('');
        if not Arr.Get(0, MsgTok) or not MsgTok.IsObject() then
            exit('');
        MsgObj := MsgTok.AsObject();
        if MsgObj.Get('text', T) and T.IsObject() then begin
            TextObj := T.AsObject();
            if TextObj.Get('body', T) and T.IsValue() then
                exit(CopyStr(T.AsValue().AsText(), 1, 2048));
        end;
        if MsgObj.Get('body', T) and T.IsValue() then
            exit(CopyStr(T.AsValue().AsText(), 1, 2048));
        exit('');
    end;

    local procedure ExtraerTextoMensajeDesdeWebhookJson(J: JsonObject): Text
    var
        L1: Text;
    begin
        L1 := LeerTextoJsonPrimerValor(J, 'texto', 'text', 'body', 'mensaje', 'message');
        if L1 <> '' then
            exit(L1);
        exit(LeerTextoJsonPrimerValor(J, 'content', 'caption', 'msg', '', ''));
    end;



    local procedure TelefonosWhatsAppMismoDestino(TelGuardado: Text; TelNuevo: Text): Boolean
    var
        A: Text;
        B: Text;
    begin
        A := SoloDigitosTelefono(TelGuardado);
        B := SoloDigitosTelefono(TelNuevo);
        if (A = '') or (B = '') then
            exit(false);
        if A = B then
            exit(true);
        if (StrLen(A) >= 9) and (StrLen(B) >= 9) then
            if CopyStr(A, StrLen(A) - 8, 9) = CopyStr(B, StrLen(B) - 8, 9) then
                exit(true);
        exit(false);
    end;

    local procedure SoloDigitosTelefono(Tel: Text): Text
    var
        i: Integer;
        Ch: Text;
        Digitos: Text;
    begin
        Tel := DelChr(Tel, '<>', ' ');
        if CopyStr(Tel, 1, 1) = '+' then
            Tel := CopyStr(Tel, 2, MaxStrLen(Tel));
        for i := 1 to StrLen(Tel) do begin
            Ch := CopyStr(Tel, i, 1);
            case Ch of
                '0', '1', '2', '3', '4', '5', '6', '7', '8', '9':
                    Digitos += Ch;
            end;
        end;
        exit(Digitos);
    end;

    local procedure RegistrarMensajeWhatsAppDesdeRespuesta(ResponseJson: Text; IdMensajeOriginalWa: Text; IdUsuarioBC: Guid; OrigenRecordId: RecordId; TextoMensajeEnviado: Text; TelefonoDestino: Text)
    var
        MsgWA: Record "Mensaje WhatsApp";
        Inc: Record Incidencias;
        WamId: Text;
        Texto: Text;
    begin
        WamId := ExtraerWamIdMetaMessages(ResponseJson);
        if WamId = '' then
            exit;
        if MsgWA.Get(WamId) then
            exit;
        MsgWA.Init();
        MsgWA."Id Mensaje WA" := CopyStr(WamId, 1, MaxStrLen(MsgWA."Id Mensaje WA"));
        MsgWA."Id Mensaje Original" := CopyStr(IdMensajeOriginalWa, 1, MaxStrLen(MsgWA."Id Mensaje Original"));
        MsgWA."Id Usuario" := IdUsuarioBC;
        MsgWA."Origen Tabla ID" := OrigenRecordId.TableNo;
        MsgWA."Origen Registro ID" := OrigenRecordId;
        MsgWA."Fecha creación" := CurrentDateTime;
        Texto := CopyStr(TextoMensajeEnviado, 1, MaxStrLen(MsgWA."Texto mensaje"));
        if Texto = '' then
            Texto := CopyStr(TryExtraerTextoDesdeRespuestaMeta(ResponseJson), 1, MaxStrLen(MsgWA."Texto mensaje"));
        MsgWA."Texto mensaje" := Texto;
        if TelefonoDestino <> '' then
            MsgWA.Validate("Teléfono", CopyStr(TelefonoDestino, 1, MaxStrLen(MsgWA."Teléfono")));
        MsgWA.Insert(true);
        if MsgWA.Get(WamId) then
            AdjuntarTextoComoDocumentoMensajeWhatsApp(MsgWA, ResponseJson, 'WhatsApp_respuesta.json');

        if OrigenRecordId.TableNo = Database::Incidencias then
            if Inc.Get(OrigenRecordId) then begin
                Inc."Id Mensaje WA" := MsgWA."Id Mensaje WA";
                Inc.Modify(false);
            end;
    end;

    procedure AbrirListaMensajesWhatsAppIncidencia(var Inc: Record Incidencias)
    var
        MensajeWA: Record "Mensaje WhatsApp";
    begin
        Inc.TestField("No.");
        MensajeWA.Reset();
        MensajeWA.SetCurrentKey("Origen Tabla ID", "Origen Registro ID");
        MensajeWA.SetRange("Origen Tabla ID", Database::Incidencias);
        MensajeWA.SetRange("Origen Registro ID", Inc.RecordId);
        Page.Run(Page::"Mensajes WhatsApp", MensajeWA);
    end;

    /// <summary>
    /// Copia documentos adjuntos del registro «Mensaje WhatsApp» cuyo id coincide con Id Mensaje Original, si existe en BC.
    /// </summary>
    procedure DescargarMediosMensajeOrigen(var MsgWA: Record "Mensaje WhatsApp")
    begin
        MsgWA.TestField("Id Mensaje Original");
        if CopiarMediosDesdeRegistroMensajeOrigen(MsgWA) then
            exit;
        Error('No hay documentos adjuntos en el mensaje original en BC. El mensaje citado (Id Mensaje Original) debe existir ya con adjuntos (p. ej. notificado antes por el webhook con medios_base64).');
    end;

    /// <summary>
    /// Registra una respuesta entrante enviada por la aplicación intermedia (webhook WhatsApp ya normalizado).
    /// Claves admitidas para el id del mensaje nuevo: id_mensaje, message_id, id, wamid.
    /// Contexto / mensaje al que responde: id_contexto, context_id, id_mensaje_original, replied_to.
    /// Teléfono remitente: telefono, from, wa_id (opcional, para enlazar usuario Gtask).
    /// Texto del mensaje: texto, text, body, mensaje, message, content, caption, msg (también se devuelve en la respuesta como "texto").
    /// Opcional: medios_base64 (o data:…;base64,…) se guarda como adjunto; extensión según medios_mime_type, mime_type o tipo_mensaje.
    /// Si el texto indica cierre (p. ej. finalizado, resuelto, terminado o variantes) y el mensaje está ligado a una incidencia, la incidencia pasa a Cerrada y el medio se copia a Imagenes Orden fijación (Nº Orden de la incidencia).
    /// </summary>
    internal procedure ProcesarWebhookRespuestaWhatsApp(JsonText: Text): Text
    var
        J: JsonObject;
        JOut: JsonObject;
        T: JsonToken;
        WamId: Text;
        ContextId: Text;
        Telefono: Text;
        MsgWA: Record "Mensaje WhatsApp";
        MsgOrigen: Record "Mensaje WhatsApp";
        UserG: Record UsuariosGtask;
        GuidUsuario: Guid;
        ResultTxt: Text;
        TempMedios: Codeunit "Temp Blob";
        HayMedios: Boolean;
        TxtWebhook: Text;
        Incidencia: Record Incidencias;
        IdRegistroT: Text;
        IdTablaTxt: Text;
        IdTablaInt: Integer;
        Enviado: text;
    begin
        Clear(JOut);
        if JsonText = '' then begin
            JOut.Add('ok', false);
            JOut.Add('error', 'Cuerpo vacío');
            JOut.WriteTo(ResultTxt);
            exit(ResultTxt);
        end;
        if not J.ReadFrom(JsonText) then begin
            JOut.Add('ok', false);
            JOut.Add('error', 'JSON inválido');
            JOut.WriteTo(ResultTxt);
            exit(ResultTxt);
        end;
        if J.Get('payload', T) and T.IsObject() then
            J := T.AsObject();

        WamId := LeerTextoJsonPrimerValor(J, 'id_mensaje', 'message_id', 'id', 'wamid', '');
        if WamId = '' then begin
            JOut.Add('ok', false);
            JOut.Add('error', 'Falta id del mensaje (id_mensaje / message_id / id / wamid)');
            JOut.WriteTo(ResultTxt);
            exit(ResultTxt);
        end;
        WamId := CopyStr(WamId, 1, 200);

        Telefono := DelChr(LeerTextoJsonPrimerValor(J, 'telefono', 'from', 'wa_id', 'phone', ''), '<>', ' ');
        Clear(GuidUsuario);
        if Telefono <> '' then begin
            UserG.Reset();
            UserG.SetRange("Teléfono", CopyStr(Telefono, 1, MaxStrLen(UserG."Teléfono")));
            if UserG.FindFirst() then
                GuidUsuario := UserG."Id Usuario";
        end;
        //Leer 'enviado'
        Enviado := LeerTextoJsonPrimerValor(J, 'enviado', '', '', '', '');


        if MsgWA.Get(WamId) then begin
            // Recarga del mismo id_mensaje: actualizar texto/teléfono y volver a adjuntar si viene medios_base64
            TxtWebhook := ExtraerTextoMensajeDesdeWebhookJson(J);
            if TxtWebhook <> '' then
                MsgWA."Texto mensaje" := CopyStr(TxtWebhook, 1, MaxStrLen(MsgWA."Texto mensaje"));
            if Telefono <> '' then
                MsgWA.Validate("Teléfono", CopyStr(Telefono, 1, MaxStrLen(MsgWA."Teléfono")));
            if Enviado = 'true' then
                MsgWA."Mensaje enviado" := true
            else
                MsgWA."Mensaje enviado" := false;
            MsgWA.Modify(true);
            MsgWA.Get(WamId);
            HayMedios := TryRellenarTempBlobMediosBase64DesdeJson(J, TempMedios);
            if HayMedios then
                AdjuntarDesdeTempBlobMensajeWhatsApp(MsgWA, TempMedios, NombreAdjuntoMedioDesdeJson(J, 'WhatsApp_medio'));
            TratarCierreIncidenciaSiMensajeWhatsApp(MsgWA, HayMedios, TempMedios, NombreAdjuntoMedioDesdeJson(J, 'WhatsApp_medio'));
            Commit();

            JOut.Add('ok', true);
            JOut.Add('duplicado', true);
            JOut.Add('id_mensaje', WamId);
            JOut.Add('texto', MsgWA."Texto mensaje");
            JOut.WriteTo(ResultTxt);
            exit(ResultTxt);
        end;

        ContextId := CopyStr(LeerTextoJsonPrimerValor(J, 'id_contexto', 'context_id', 'id_mensaje_original', 'replied_to', 'parent_id'), 1, 200);
        IdRegistroT := CopyStr(LeerTextoJsonPrimerValor(J, 'id_registro', 'IdRegistro', 'id_incidencia', 'identificador_registro', 'IdIncidencia'), 1, 200);
        IdTablaTxt := LeerTextoJsonPrimerValor(J, 'id_tabla', 'IdTabla', '', '', '');
        Clear(IdTablaInt);
        if IdTablaTxt <> '' then
            Evaluate(IdTablaInt, IdTablaTxt);
        if (IdTablaInt = 0) and (IdRegistroT <> '') then
            IdTablaInt := Database::Incidencias;
        MsgWA.Init();
        MsgWA."Id Mensaje WA" := WamId;
        MsgWA."Id Mensaje Original" := ContextId;
        MsgWA."Fecha creación" := CurrentDateTime;
        if Enviado = 'true' then
            MsgWA."Mensaje enviado" := true
        else
            MsgWA."Mensaje enviado" := false;
        if ContextId <> '' then begin
            if MsgOrigen.Get(ContextId) then begin
                MsgWA."Origen Tabla ID" := MsgOrigen."Origen Tabla ID";
                MsgWA."Origen Registro ID" := MsgOrigen."Origen Registro ID";
                if IsNullGuid(GuidUsuario) then
                    GuidUsuario := MsgOrigen."Id Usuario";
            end;
        end;
        If (IdRegistroT <> '') and (IdTablaInt = Database::Incidencias) then begin
            if Incidencia.Get(IdRegistroT) then begin
                MsgWA."Origen Tabla ID" := Database::Incidencias;
                MsgWA."Origen Registro ID" := Incidencia.RecordId;
            end;
        end;
        MsgWA."Id Usuario" := GuidUsuario;
        MsgWA."Texto mensaje" := CopyStr(ExtraerTextoMensajeDesdeWebhookJson(J), 1, MaxStrLen(MsgWA."Texto mensaje"));
        if Telefono <> '' then
            MsgWA.Validate("Teléfono", CopyStr(Telefono, 1, MaxStrLen(MsgWA."Teléfono")));
        HayMedios := TryRellenarTempBlobMediosBase64DesdeJson(J, TempMedios);
        MsgWA.Insert(true);
        if MsgWA.Get(WamId) then begin
            AdjuntarTextoComoDocumentoMensajeWhatsApp(MsgWA, JsonText, 'WhatsApp_respuesta.json');
            if HayMedios then
                AdjuntarDesdeTempBlobMensajeWhatsApp(MsgWA, TempMedios, NombreAdjuntoMedioDesdeJson(J, 'WhatsApp_medio'));
            TratarCierreIncidenciaSiMensajeWhatsApp(MsgWA, HayMedios, TempMedios, NombreAdjuntoMedioDesdeJson(J, 'WhatsApp_medio'));
        end;
        Commit();

        JOut.Add('ok', true);
        JOut.Add('id_mensaje', WamId);
        if ContextId <> '' then
            JOut.Add('id_contexto', ContextId);
        JOut.Add('texto', MsgWA."Texto mensaje");
        JOut.WriteTo(ResultTxt);
        exit(ResultTxt);
    end;

    local procedure CopiarMediosDesdeRegistroMensajeOrigen(var MsgWA: Record "Mensaje WhatsApp"): Boolean
    var
        MsgOrigen: Record "Mensaje WhatsApp";
    begin
        if not MsgOrigen.Get(MsgWA."Id Mensaje Original") then
            exit(false);
        exit(CopiarDocumentosAdjuntosMensajeWhatsApp(MsgOrigen, MsgWA));
    end;

    local procedure ExtraerMimeMediosDesdeWebhookJson(J: JsonObject): Text
    begin
        exit(LeerTextoJsonPrimerValor(J, 'medios_mime_type', 'mime_type', '', '', ''));
    end;

    local procedure ExtraerTipoMensajeDesdeWebhookJson(J: JsonObject): Text
    begin
        exit(LeerTextoJsonPrimerValor(J, 'tipo_mensaje', 'type', 'message_type', '', ''));
    end;

    local procedure NombreAdjuntoMedioDesdeJson(J: JsonObject; PrefijoBase: Text): Text
    var
        Ext: Text[10];
    begin
        Ext := ExtensionAdjuntoDesdeMimeYTipo(ExtraerMimeMediosDesdeWebhookJson(J), ExtraerTipoMensajeDesdeWebhookJson(J));
        exit(CopyStr(PrefijoBase + Ext, 1, 250));
    end;

    local procedure ExtensionAdjuntoDesdeMimeYTipo(MimeCompleto: Text; TipoMensaje: Text): Text[10]
    var
        Mime: Text;
        Tipo: Text;
        P: Integer;
    begin
        Mime := LowerCase(DelChr(MimeCompleto, '<>', ' '));
        P := StrPos(Mime, ';');
        if P > 0 then
            Mime := CopyStr(Mime, 1, P - 1);
        Tipo := LowerCase(DelChr(TipoMensaje, '<>', ' '));

        case Mime of
            'image/jpeg',
            'image/jpg':
                exit('.jpg');
            'image/png':
                exit('.png');
            'image/gif':
                exit('.gif');
            'image/webp':
                exit('.webp');
            'video/mp4':
                exit('.mp4');
            'video/3gpp':
                exit('.3gp');
            'audio/ogg',
            'audio/opus',
            'audio/webm':
                exit('.ogg');
            'audio/mpeg':
                exit('.mp3');
            'audio/mp4':
                exit('.m4a');
            'application/pdf':
                exit('.pdf');
        end;

        case Tipo of
            'image':
                exit('.jpg');
            'video':
                exit('.mp4');
            'audio':
                exit('.ogg');
            'document':
                exit('.pdf');
            'sticker':
                exit('.webp');
        end;
        exit('.jpg');
    end;

    local procedure QuitarPrefijoDataUrlBase64(var B64: Text)
    var
        I: Integer;
    begin
        I := StrPos(B64, ';base64,');
        if I > 0 then
            B64 := CopyStr(B64, I + 8, StrLen(B64));
    end;

    local procedure TryRellenarTempBlobMediosBase64DesdeJson(J: JsonObject; var TempBlob: Codeunit "Temp Blob"): Boolean
    var
        T: JsonToken;
        B64: Text;
        Base64Convert: Codeunit "Base64 Convert";
        OutS: OutStream;
    begin
        Clear(TempBlob);
        if not J.Get('medios_base64', T) then
            exit(false);
        if not T.IsValue() then
            exit(false);
        B64 := T.AsValue().AsText();
        if B64 = '' then
            exit(false);
        QuitarPrefijoDataUrlBase64(B64);
        TempBlob.CreateOutStream(OutS);
        Base64Convert.FromBase64(B64, OutS);
        exit(true);
    end;

    local procedure AdjuntarTextoComoDocumentoMensajeWhatsApp(var MsgWA: Record "Mensaje WhatsApp"; Contenido: Text; NombreArchivo: Text)
    var
        RecRef: RecordRef;
        TempBlob: Codeunit "Temp Blob";
        OutS: OutStream;
        InS: InStream;
        Doc: Record "Document Attachment";
    begin
        if Contenido = '' then
            exit;
        if not MsgWA.Get(MsgWA."Id Mensaje WA") then
            exit;
        if MsgWA."Nº registro adjuntos" = 0 then
            MsgWA.AssignNroRegistroAdjuntos();
        Clear(TempBlob);
        TempBlob.CreateOutStream(OutS, TEXTENCODING::UTF8);
        OutS.WriteText(Contenido);
        TempBlob.CreateInStream(InS, TEXTENCODING::UTF8);
        RecRef.Open(Database::"Mensaje WhatsApp");
        RecRef.Get(MsgWA.RecordId);
        Doc.SaveAttachmentFromStream(InS, RecRef, NombreArchivo);
        RecRef.Close();
    end;

    local procedure AdjuntarDesdeTempBlobMensajeWhatsApp(var MsgWA: Record "Mensaje WhatsApp"; var TempBlob: Codeunit "Temp Blob"; NombreArchivo: Text)
    var
        RecRef: RecordRef;
        InS: InStream;
        Doc: Record "Document Attachment";
    begin
        TempBlob.CreateInStream(InS);
        if InS.Length = 0 then
            exit;
        if not MsgWA.Get(MsgWA."Id Mensaje WA") then
            exit;
        if MsgWA."Nº registro adjuntos" = 0 then
            MsgWA.AssignNroRegistroAdjuntos();
        RecRef.Open(Database::"Mensaje WhatsApp");
        RecRef.Get(MsgWA.RecordId);
        Doc.SaveAttachmentFromStream(InS, RecRef, NombreArchivo);
        RecRef.Close();
    end;



    local procedure CopiarDocumentosAdjuntosMensajeWhatsApp(MsgOrigen: Record "Mensaje WhatsApp"; var MsgDest: Record "Mensaje WhatsApp"): Boolean
    var
        DocFrom: Record "Document Attachment";
        RecRefDest: RecordRef;
        TempBlob: Codeunit "Temp Blob";
        OutS: OutStream;
        InS: InStream;
        DocBl: Record "Document Attachment";
        Nombre: Text;
        Any: Boolean;
    begin
        Any := false;
        if MsgOrigen."Nº registro adjuntos" = 0 then
            exit(false);
        if MsgDest."Nº registro adjuntos" = 0 then
            MsgDest.AssignNroRegistroAdjuntos();
        DocFrom.SetRange("Table ID", Database::"Mensaje WhatsApp");
        if MsgOrigen."No. doc. adjuntos" <> '' then
            DocFrom.SetRange("No.", MsgOrigen."No. doc. adjuntos")
        else
            DocFrom.SetRange("No.", CopyStr(Format(MsgOrigen."Nº registro adjuntos"), 1, MaxStrLen(DocFrom."No.")));
        if not DocFrom.FindSet() then
            exit(false);
        RecRefDest.Open(Database::"Mensaje WhatsApp");
        RecRefDest.Get(MsgDest.RecordId);
        repeat
            DocFrom.CalcFields("Document Reference ID");
            if DocFrom."Document Reference ID".HasValue then begin
                Clear(TempBlob);
                TempBlob.CreateOutStream(OutS);
                DocFrom."Document Reference ID".ExportStream(OutS);
                TempBlob.CreateInStream(InS);
                Nombre := DocFrom."File Name";
                if Nombre = '' then
                    Nombre := StrSubstNo('WhatsApp_adj_%1', DocFrom."Line No.");
                DocBl.SaveAttachmentFromStream(InS, RecRefDest, Nombre);
                Any := true;
            end;
        until DocFrom.Next() = 0;
        RecRefDest.Close();
        if Any then
            MsgDest.Get(MsgDest."Id Mensaje WA");
        exit(Any);
    end;

    /// <summary>
    /// Si el texto contiene palabras de cierre (finalizado, resuelto, terminado, etc.) y el mensaje está ligado a una incidencia,
    /// pasa la incidencia a Cerrada y, si hay medio en TempBlob, lo registra en Imagenes Orden fijación (Nº Orden de la incidencia, Es Incidencia).
    /// </summary>
    local procedure TratarCierreIncidenciaSiMensajeWhatsApp(var MsgWA: Record "Mensaje WhatsApp"; HayMedios: Boolean; var TempMedios: Codeunit "Temp Blob"; NombreArchivoMedio: Text)
    var
        Incidencia: Record Incidencias;
        Imagenes: Record "Imagenes Orden fijación";
        InS: InStream;
        Control: Codeunit "ControlProcesos";
        Gtask: Codeunit Gtask;
        NextImg: Integer;
        Nombre: Text;
        UserG: Record UsuariosGtask;
    begin
        if not TextoIndicaCierreIncidenciaWhatsApp(MsgWA."Texto mensaje") then
            exit;
        if MsgWA."Origen Tabla ID" <> Database::Incidencias then
            exit;
        if not Incidencia.Get(MsgWA."Origen Registro ID") then
            exit;

        Incidencia.Estado := Incidencia.Estado::Cerrada;
        //if Incidencia."Fecha Actuacion" = 0DT then
        Incidencia."Fecha Actuacion" := CurrentDateTime;
        // Busca usuario con nº de telefono del whatsapp y lo asigna a la incidencia
        UserG.Reset();
        UserG.SetRange("Teléfono", MsgWA."Teléfono");
        if UserG.FindFirst() then
            Incidencia."Usuario Asignado" := UserG."Id Usuario";
        Incidencia.Modify(true);

        if not HayMedios then
            exit;
        TempMedios.CreateInStream(InS);
        if InS.Length = 0 then
            exit;

        Imagenes.SetRange("Nº Orden", Incidencia."Nº Orden");
        Imagenes.SetRange("Es Incidencia", true);
        if Imagenes.FindLast() then
            NextImg := Imagenes."Nº Imagen" + 1
        else
            NextImg := 1;
        Imagenes.Init();
        Imagenes."Nº Orden" := Incidencia."Nº Orden";
        Imagenes."Nº Imagen" := NextImg;
        Imagenes."Es Incidencia" := true;
        Nombre := CopyStr(NombreArchivoMedio, 1, MaxStrLen(Imagenes.Nombre));
        if Nombre = '' then
            Nombre := CopyStr(StrSubstNo('WhatsApp_cierre_%1', NextImg), 1, MaxStrLen(Imagenes.Nombre));
        Imagenes.Nombre := Nombre;
#if CLEAN27
        Control.InsertAttachment(Imagenes, InS, Nombre, true);
#else
        Imagenes.InsertAttachment(InS, Nombre, true);
#endif
        Gtask.ModifyTareaIncidencia(Incidencia);
        //Nortificar a los usuarios comunicados por whtasApp, que la terea a finalizado
        NotificarUsuariosComunicadosPorWhatsApp(Incidencia);

    end;

    local procedure TextoIndicaCierreIncidenciaWhatsApp(Txt: Text): Boolean
    var
        LowerTxt: Text;
        Len: Integer;
        i: Integer;
        j: Integer;
        Word: Text;
    begin
        if Txt = '' then
            exit(false);
        LowerTxt := LowerCase(Txt);
        Len := StrLen(LowerTxt);
        i := 1;
        while i <= Len do begin
            while (i <= Len) and EsSeparadorPalabraWhatsApp(CopyStr(LowerTxt, i, 1)) do
                i += 1;
            if i > Len then
                break;
            j := i;
            while (j <= Len) and not EsSeparadorPalabraWhatsApp(CopyStr(LowerTxt, j, 1)) do
                j += 1;
            Word := CopyStr(LowerTxt, i, j - i);
            if PalabraIndicaCierreIncidenciaWhatsApp(Word) then
                exit(true);
            i := j;
        end;
        exit(false);
    end;

    local procedure EsSeparadorPalabraWhatsApp(Ch: Text): Boolean
    begin
        if Ch = '' then
            exit(false);
        exit((Ch = ' ') or (Ch = '.') or (Ch = ',') or (Ch = ';') or (Ch = ':') or
          (Ch = '!') or (Ch = '?') or (Ch = '"') or (Ch = '''') or (Ch = '(') or (Ch = ')'));
    end;

    local procedure PalabraIndicaCierreIncidenciaWhatsApp(Word: Text): Boolean
    var
        W: Text;
    begin
        W := DelChr(Word, '<>', '');
        if W = '' then
            exit(false);
        case W of
            'finalizado', 'finalizada', 'resuelto', 'resuelta', 'terminado', 'terminada',
            'cerrado', 'cerrada', 'completado', 'completada', 'solucionado', 'solucionada',
            'listo', 'lista', 'hecho', 'hecha':
                exit(true);
        end;
        if StrLen(W) >= 7 then
            if CopyStr(W, 1, 7) = 'finaliz' then
                exit(true);
        if StrLen(W) >= 6 then
            if CopyStr(W, 1, 6) = 'resuel' then
                exit(true);
        if StrLen(W) >= 6 then
            if CopyStr(W, 1, 6) = 'cerrad' then
                exit(true);
        if StrLen(W) >= 7 then
            if CopyStr(W, 1, 7) = 'complet' then
                exit(true);
        exit(false);
    end;

    local procedure LeerTextoJsonPrimerValor(J: JsonObject; K1: Text; K2: Text; K3: Text; K4: Text; K5: Text): Text
    var
        Tok: JsonToken;
    begin
        if (K1 <> '') and J.Get(K1, Tok) and Tok.IsValue() then
            exit(Tok.AsValue().AsText());
        if (K2 <> '') and J.Get(K2, Tok) and Tok.IsValue() then
            exit(Tok.AsValue().AsText());
        if (K3 <> '') and J.Get(K3, Tok) and Tok.IsValue() then
            exit(Tok.AsValue().AsText());
        if (K4 <> '') and J.Get(K4, Tok) and Tok.IsValue() then
            exit(Tok.AsValue().AsText());
        if (K5 <> '') and J.Get(K5, Tok) and Tok.IsValue() then
            exit(Tok.AsValue().AsText());
        exit('');
    end;


    procedure NotificarUsuariosComunicadosPorWhatsApp(rDet: Record Incidencias): Boolean
    var
        UserG: Record UsuariosGtask;
        MensajeMeta: Text;
        EnviadoASC: Boolean;
        Usuario: Record UsuariosGtask;
        UserGtaskMalla: Record UsuariosGtask;
        UsuariosGtaskxCatego: Record "User Task Group Member";
        Procesos_GTask: Codeunit Procesos_GTask;
        GuidEmt: Guid;
        ParadasBus: Record "Emplazamientos";
        Recurso: Record Resource;
        UserTask: Record "User Task";
    begin
        EnviadoASC := false;
        Clear(MensajeMeta);
        if rDet."Es Peticion" then
            MensajeMeta := StrSubstNo('Orden de trabajo finalizada nº %1: %2', rDet."No.", rDet.Descripción)
        else
            MensajeMeta := StrSubstNo('Incidencia finalizada nº %1: %2', rDet."No.", rDet.Descripción);
        if rDet.Recurso <> '' then begin
            if rDet."Tipo Elemento" = rDet."Tipo Elemento"::Parada then begin
                MensajeMeta += ' | Parada: ' + rDet.Recurso;
                if ParadasBus.Get(ParadasBus."Tipo Emplazamiento"::Opis, rDet.Recurso) then
                    MensajeMeta += ' | Parada: ' + ParadasBus."Descripción";
            end else begin
                If not Recurso.Get(rDet.Recurso) then
                    Recurso.Init();

                MensajeMeta += ' | Recurso: ' + rDet.Recurso + ' ' + Recurso.Name;
            end;
        end;
        MensajeMeta += ' — EMTGis https://taller.malla.es/?id=' + CopyStr(rDet."No.", 1, MaxStrLen(rDet."No."));
        Usuario.Reset();
        if rDet.Id_Tarea <> 0 then begin
            UserTask.Get(rDet.Id_Tarea);
            Usuario.SetRange("Id Usuario", UserTask.Supervisor);
            UsuariosGtaskxCatego.SetRange("User Task Group Code", UserTask."User Task Group Assigned To");
        end else begin
            Usuario.SetRange("Id Usuario", rDet.Usuario);
            UsuariosGtaskxCatego.SetRange("User Task Group Code", rDet."User Task Group");
        end;
        If not Usuario.FindSet() then
            Usuario.init;
        //Para el usurio 34651049109 el guid es {6a7fff89-f519-4695-bc0b-4c414b6e0736}
        //Para el usurio 34605264114 el guid es {ce35a5ab-f8f2-4634-8437-f83f4d99c820}

        //Recuperar el detalle de la categoría de todos los usuario de enviar whatsapp
        UsuariosGtaskxCatego.SetRange("Enviar Whatsapp", true);
        if UsuariosGtaskxCatego.FindSet() then
            repeat
                UserGtaskMalla.Reset();
                UserGtaskMalla.SetRange("Id Usuario", UsuariosGtaskxCatego."User Security ID");
                if UserGtaskMalla.FindSet() then
                    Procesos_GTask.EnviarMetaWhatsAppIncidenciaEmt(UserGtaskMalla."Teléfono", MensajeMeta, Usuario.Nombre, 'EMTGis', rDet.RecordId, UserGtaskMalla."Id Usuario", '', UserGtaskMalla.Nombre);
                if UserGtaskMalla."Teléfono" = '34651049109' then
                    EnviadoASC := true;
            until UsuariosGtaskxCatego.Next() = 0;
        If not EnviadoASC then begin
            GuidEmt := CreateGuid();
            Evaluate(GuidEmt, '{6a7fff89-f519-4695-bc0b-4c414b6e0736}');

            Procesos_GTask.EnviarMetaWhatsAppIncidenciaEmt('34651049109', MensajeMeta, Usuario.Nombre, 'EMTGis', rDet.RecordId, GuidEmt, '', 'Andreu');
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Time Sheet Line", 'OnValidateTypeOnAfterClearFields', '', false, false)]
    local procedure OnValidateTypeOnAfterClearFields(var TimeSheetLine: Record "Time Sheet Line")
    var
        TimeSheetHeader: Record "Time Sheet Header";
        Employee: Record Employee;
        UsuariosGtask: Record UsuariosGtask;
    begin
        if not TimeSheetHeader.Get(TimeSheetLine."Time Sheet No.") then
            exit;
        if TimeSheetHeader."Resource No." <> '' then
            exit;
        UsuariosGtask.SetRange("Id Usuario", UserSecurityId());
        if not UsuariosGtask.FindFirst() then
            Error('No se ha encontrado el usuario %1 en la tabla UsuariosGtask', UserId());
        UsuariosGtask.TestField("Empleado");
        Employee.Get(UsuariosGtask."Empleado");
        Employee.TestField("Resource No.");
        TimeSheetHeader."Resource No." := Employee."Resource No.";
        TimeSheetHeader.Modify();

    end;
    //On Insert TimeSheatHeader
    [EventSubscriber(ObjectType::Table, Database::"Time Sheet Header", 'OnAfterInsertEvent', '', false, false)]
    local procedure OnAfterInsertEvent(var Rec: Record "Time Sheet Header")
    var
        TimeSheetLine: Record "Time Sheet Line";
        Employee: Record Employee;
        UsuariosGtask: Record UsuariosGtask;
    begin
        if Rec."Resource No." <> '' then
            exit;
        UsuariosGtask.SetRange("Id Usuario", UserSecurityId());
        if not UsuariosGtask.FindFirst() then
            Error('No se ha encontrado el usuario %1 en la tabla UsuariosGtask', UserId());
        UsuariosGtask.TestField("Empleado");
        Employee.Get(UsuariosGtask."Empleado");
        Employee.TestField("Resource No.");
        Rec."Resource No." := Employee."Resource No.";

    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Change Log Management", 'OnAfterIsAlwaysLoggedTable', '', false, false)]
    local procedure OnAfterIsAlwaysLoggedTableEmplazamientos(TableID: Integer; var AlwaysLogTable: Boolean)
    begin
        if TableID = Database::Emplazamientos then
            AlwaysLogTable := true;
    end;

    procedure CargarLineas(var Buffer: Record "User Task" temporary; Emplazamiento: Record Emplazamientos)
    var
        UserTask: Record "User Task";
        ChangeLogEntry: Record "Change Log Entry";
        TareasYaMostradas: List of [Integer];
        LineId: Integer;
    begin
        Buffer.Reset();
        Buffer.DeleteAll();
        if Emplazamiento."Nº Emplazamiento" = '' then
            exit;

        ChangeLogEntry.SetRange("Table No.", Database::Emplazamientos);
        ChangeLogEntry.SetRange("Record ID", Emplazamiento.RecordId);
        if ChangeLogEntry.IsEmpty() then begin
            ChangeLogEntry.SetRange("Record ID");
            ChangeLogEntry.SetRange("Primary Key Field 2 Value", Emplazamiento."Nº Emplazamiento");
        end;
        if ChangeLogEntry.FindSet() then
            repeat
                AgregarLineaCambio(Buffer, ChangeLogEntry, Emplazamiento, LineId);
            until ChangeLogEntry.Next() = 0;

        UserTask.Reset();
        UserTask.SetRange(Id_record, Emplazamiento.RecordId);
        if UserTask.FindSet() then
            repeat
                if not TareaYaIncluida(TareasYaMostradas, UserTask.ID) then
                    AgregarLineaTarea(Buffer, UserTask, LineId, TareasYaMostradas);
            until UserTask.Next() = 0;

        UserTask.Reset();
        UserTask.SetRange(TipoTarea, Emplazamiento."Nº Emplazamiento");
        if UserTask.FindSet() then
            repeat
                if not TareaYaIncluida(TareasYaMostradas, UserTask.ID) then
                    AgregarLineaTarea(Buffer, UserTask, LineId, TareasYaMostradas);
            until UserTask.Next() = 0;

        Buffer.SetCurrentKey("Start DateTime");
        Buffer.Ascending(false);
    end;

    local procedure AgregarLineaCambio(var Buffer: Record "User Task" temporary; ChangeLogEntry: Record "Change Log Entry"; Emplazamiento: Record Emplazamientos; var LineId: Integer)
    var
        User: Record User;
        Campo: Text;
        Descripcion: Text;
    begin
        LineId += 1;
        Buffer.Init();
        Buffer.ID := LineId;
        Buffer.Resource := 'CAMBIO';
        Buffer."Start DateTime" := ChangeLogEntry."Date and Time";
        Buffer.Estado := Buffer.Estado::Finalizado;
        Buffer.Id_record := Emplazamiento.RecordId;
        Buffer.TareaAnterior := ChangeLogEntry."Entry No.";
        Buffer.TipoTarea := Emplazamiento."Nº Emplazamiento";
        Buffer."No." := CopyStr(Format(ChangeLogEntry."Entry No."), 1, MaxStrLen(Buffer."No."));

        ChangeLogEntry.CalcFields("Field Caption");
        Campo := ChangeLogEntry."Field Caption";
        if Campo = '' then
            Campo := StrSubstNo('Campo %1', ChangeLogEntry."Field No.");

        case ChangeLogEntry."Type of Change" of
            ChangeLogEntry."Type of Change"::Insertion:
                begin
                    Buffer.Title := CopyStr('Alta · ' + Campo, 1, MaxStrLen(Buffer.Title));
                    Descripcion := CopyStr(ChangeLogEntry."New Value", 1, 250);
                end;
            ChangeLogEntry."Type of Change"::Deletion:
                begin
                    Buffer.Title := CopyStr('Baja · ' + Campo, 1, MaxStrLen(Buffer.Title));
                    Descripcion := CopyStr(ChangeLogEntry."Old Value", 1, 250);
                end;
            else begin
                Buffer.Title := CopyStr(Campo, 1, MaxStrLen(Buffer.Title));
                Descripcion := CopyStr(StrSubstNo('%1 → %2', ChangeLogEntry."Old Value", ChangeLogEntry."New Value"), 1, 250);
            end;
        end;
        Buffer.SetDescription(Descripcion);

        User.SetRange("User Name", ChangeLogEntry."User ID");
        if User.FindFirst() then
            Buffer."Assigned To" := User."User Security ID";

        Buffer.Insert(false);
    end;

    local procedure AgregarLineaTarea(var Buffer: Record "User Task" temporary; UserTask: Record "User Task"; var LineId: Integer; var TareasYaMostradas: List of [Integer])
    begin
        LineId += 1;
        Buffer.Init();
        Buffer.TransferFields(UserTask, false);
        Buffer.ID := LineId;
        Buffer.TareaAnterior := UserTask.ID;
        Buffer.Id_record := UserTask.Id_record;
        if Buffer.Resource = '' then
            Buffer.Resource := 'TAREA';
        Buffer.Insert(false);
        if UserTask.ID <> 0 then
            TareasYaMostradas.Add(UserTask.ID);
    end;

    local procedure TareaYaIncluida(TareasYaMostradas: List of [Integer]; TaskId: Integer): Boolean
    var
        Id: Integer;
    begin
        if TaskId = 0 then
            exit(false);
        foreach Id in TareasYaMostradas do
            if Id = TaskId then
                exit(true);
        exit(false);
    end;

    procedure LineaLogTieneAdjuntos(BufferLine: Record "User Task" temporary): Boolean
    var
        Incidencias: Record Incidencias;
        Imagenes: Record "Imagenes Orden fijación";
        UserTask: Record "User Task";
    begin
        if BufferLine.Resource = 'CAMBIO' then
            exit(false);

        if BufferLine.Id_record.TableNo = Database::Incidencias then begin
            if Incidencias.Get(BufferLine.Id_record) then begin
                if Incidencias."Nº Orden" <> 0 then begin
                    Imagenes.SetRange("Nº Orden", Incidencias."Nº Orden");
                    Imagenes.SetRange("Es Incidencia", true);
                    if not Imagenes.IsEmpty() then
                        exit(true);
                end;
                if (Incidencias.Id_Tarea <> 0) and UserTask.Get(Incidencias.Id_Tarea) then
                    if TareaTieneDocumentosAdjuntos(UserTask) then
                        exit(true);
            end;
        end;

        if (BufferLine.TareaAnterior <> 0) and UserTask.Get(BufferLine.TareaAnterior) then
            exit(TareaTieneDocumentosAdjuntos(UserTask));

        if BufferLine.Id_record.TableNo = Database::"User Task" then
            if UserTask.Get(BufferLine.Id_record) then
                exit(TareaTieneDocumentosAdjuntos(UserTask));

        exit(false);
    end;

    local procedure TareaTieneDocumentosAdjuntos(UserTask: Record "User Task"): Boolean
    var
        DocAttach: Record "Document Attachment";
    begin
        if UserTask."No." = '' then
            exit(false);
        DocAttach.SetRange("Table ID", Database::"User Task");
        DocAttach.SetRange("No.", UserTask."No.");
        exit(not DocAttach.IsEmpty());
    end;

    procedure AbrirRegistroOrigen(BufferLine: Record "User Task" temporary)
    var
        Incidencias: Record Incidencias;
        UserTask: Record "User Task";
        Emplazamientos: Record Emplazamientos;
        ChangeLogEntry: Record "Change Log Entry";
        Gtask: Codeunit Gtask;
    begin
        if BufferLine.Resource = 'CAMBIO' then begin
            if Emplazamientos.Get(BufferLine.Id_record) then
                Page.Run(Page::"Ficha Parada Bus", Emplazamientos)
            else
                if ChangeLogEntry.Get(BufferLine.TareaAnterior) then
                    Page.Run(Page::"Change Log Entries", ChangeLogEntry);
            exit;
        end;

        if BufferLine.Id_record.TableNo = Database::Incidencias then begin
            Incidencias.Get(BufferLine.Id_record);
            if Incidencias."Es Peticion" then begin
                Gtask.AsegurarParteMantenimiento(Incidencias);
                Page.Run(Page::"Ordenes Trabajo", Incidencias);
            end else
                Page.Run(Page::"Incidencias Taller", Incidencias);
            exit;
        end;

        if BufferLine.TareaAnterior <> 0 then
            if UserTask.Get(BufferLine.TareaAnterior) then
                Page.Run(Page::"User Task Card", UserTask);
    end;

    /// <summary>
    /// Envía correos de aviso para tareas con FechaAviso = hoy. Pensado para la cola de trabajos (codeunit GTask).
    /// </summary>
    procedure EnviarAvisosTareasProgramadas()
    var
        UserTask: Record "User Task";
        User: Record User;
        EmailResponsable: Text;
        EmailSupervisor: Text;
        ListaCorreos: Text;
        Motivo: Text;
        FechaVenc: Text;
    begin
        UserTask.Reset();
        UserTask.SetRange(Avisar, true);
        UserTask.SetRange(AvisoEnviado, false);
        UserTask.SetRange(FechaAviso, WorkDate());
        UserTask.SetFilter(Estado, '%1|%2', UserTask.Estado::Pendiente, UserTask.Estado::"En Proceso");
        if not UserTask.FindSet() then
            exit;

        repeat
            if UserTask."Due DateTime" = 0DT then
                FechaVenc := 'sin fecha'
            else
                FechaVenc := Format(DT2Date(UserTask."Due DateTime"));

            Email(UserTask, EmailResponsable, EmailSupervisor);
            if EmailResponsable = '' then begin
                User.SetRange("User Security ID", UserTask."Assigned To");
                if User.FindFirst() then
                    EmailResponsable := User."Contact Email";
            end;
            if EmailResponsable = '' then
                continue;

            User.SetRange("User Security ID", UserTask."Assigned To");
            if not User.FindFirst() then
                Clear(User."Full Name");

            Motivo := StrSubstNo(
                'Recordatorio: la tarea <b>%1</b> vence el %2. Revísela en Business Central.',
                UserTask.Title, FechaVenc);
            EnviaCorreo(
                UserTask."No.", UserTask.GetDescription(), false, Motivo, true,
                CopyStr('Aviso tarea: ' + UserTask.Title, 1, 250),
                EmailResponsable, EmailSupervisor, ListaCorreos, '', User."Full Name",
                false, UserTask.Id_Tarea, false, true);

            UserTask.AvisoEnviado := true;
            UserTask.Modify(true);
        until UserTask.Next() = 0;
    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task", 'OnAfterValidateEvent', 'Due DateTime', false, false)]
    local procedure UserTaskOnAfterValidateDueDateTime(var Rec: Record "User Task"; var xRec: Record "User Task"; CurrFieldNo: Integer)
    begin
        Rec.ActualizarFechaAviso();
        if Rec.FechaAviso <> xRec.FechaAviso then
            Rec.AvisoEnviado := false;
    end;

    [EventSubscriber(ObjectType::Table, Database::"User Task", OnBeforeRunReportOrPageLink, '', false, false)]
    local procedure OnBeforeRunReportOrPageLink(var UserTask: Record "User Task"; var IsHandled: Boolean)
    var
        Emplazamientos: Record Emplazamientos;
        emplazamiento: Code[20];
    begin
        if (UserTask."Categoría" = 'RECORDATORIO') or
           (UserTask."User Task Group Assigned To" = 'RECORDATORIO')
        then begin
            IsHandled := true;
            AbrirClienteRecordatorio(UserTask);
            exit;
        end;

        If UserTask."Object ID" = Page::"Ficha emplazamiento" then begin
            IsHandled := true;
            If Emplazamientos.Get(UserTask.Id_record) then begin
                if Emplazamientos."Nº Emplazamiento" <> '' then begin
                    Emplazamientos.SetRange("Nº Emplazamiento", Emplazamientos."Nº Emplazamiento");
                    Emplazamientos.SetRange("Tipo Emplazamiento", Emplazamientos."Tipo Emplazamiento");
                    Page.Run(Page::"Ficha emplazamiento", Emplazamientos);

                end;
            end else begin
                //Emplazamientos: 7059
                //1234567890123456
                Emplazamiento := Copystr(Format(UserTask.Id_record), 17, 10);
                Emplazamientos.SetRange("Nº Emplazamiento", Emplazamiento);
                if Emplazamientos.FindFirst() then
                    Emplazamiento := Emplazamientos."Nº Emplazamiento"
                else
                    Emplazamiento := '0' + Emplazamiento;
                Emplazamientos.SetRange("Nº Emplazamiento", emplazamiento);
                if Emplazamientos.FindFirst() then
                    Page.Run(Page::"Ficha emplazamiento", Emplazamientos);
            end;
        end;
    end;

    local procedure AbrirClienteRecordatorio(var UserTask: Record "User Task")
    var
        Cliente: Record Customer;
        Comentario: Record "Comment Line";
        Empresa: Text;
    begin
        Empresa := UserTask.EmpresaTarea;
        if Empresa = '' then
            Empresa := CompanyName;

        if UserTask.Id_record.TableNo <> Database::Customer then begin
            Comentario.SetRange("Id Tarea Recordatorio", UserTask.ID);
            Comentario.SetRange(Proveedor, false);
            Comentario.SetFilter(
                "Table Name", '%1|%2',
                Comentario."Table Name"::Customer, Comentario."Table Name"::Anotaciones);
            if Comentario.FindFirst() then begin
                Comentario.RepararVinculoRecordatorio();
                UserTask.Get(UserTask.ID);
                Empresa := UserTask.EmpresaTarea;
                if Empresa = '' then
                    Empresa := CompanyName;
            end;
        end;

        Cliente.ChangeCompany(Empresa);
        if UserTask.Id_record.TableNo <> Database::Customer then
            Error('No se ha podido localizar el cliente asociado a la tarea %1.', UserTask.ID);
        if not Cliente.Get(UserTask.Id_record) then
            Error('No se ha podido localizar el cliente asociado a la tarea %1 en la empresa %2.', UserTask.ID, Empresa);

        Page.Run(Page::"Customer Card", Cliente);
    end;

    [EventSubscriber(ObjectType::Table, Database::"To-do", 'OnAfterSetFilterFromTask', '', false, false)]
    local procedure OnAfterSetFilterFromTask(var ToTask: Record "To-do"; var FromTask: Record "To-do")
    var
        Emplazamiento: Record Emplazamientos;
    begin
        if FromTask."Contact No." <> '' then begin
            Emplazamiento.SetRange("Nº Emplazamiento", FromTask."Contact No.");
            if Emplazamiento.FindFirst() then
                ToTask.SetRange("Contact No.", Emplazamiento."Nº Emplazamiento");
        end;
    end;

}