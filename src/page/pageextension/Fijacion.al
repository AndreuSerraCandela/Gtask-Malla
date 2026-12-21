pageextension 92155 Fijacion extends "Ficha Orden Fijacion"
{
    layout
    {

        addafter("Imagenes Orden fijación")
        {
            part("Qrs"; "Imagenes Orden fijacion")
            {
                Caption = 'Qr''s';
                ApplicationArea = All;
                SubPageLink = "Nº Orden" = field("Nº Orden"), "Es Qr" = const(true);
            }
            part("Documentos"; "Documentos Orden Fijacion")
            {
                Caption = 'Documentos Adjuntos';
                ApplicationArea = All;
                SubPageLink = ID_Doc = field("Nº Orden");
            }
            part("Correos"; "Sent Emails List Part")

            {
                ApplicationArea = Notes;
                Visible = true;
            }
        }
        addlast(FactBoxes)
        {
            part("AttachedDocuments"; "Doc. Attachment List FactBox")
            {
                ApplicationArea = All;
                Caption = 'Todos los Adjuntos';
                Provider = "Lineas Orden Fijacion";
                SubPageLink = "Table ID" = const(Database::"Cab Orden fijación"), ID_Doc = field("Nº Orden");

            }

            part("Attached Documents"; "Doc. Attachment List FactBox")
            {
                ApplicationArea = All;
                Caption = 'Attachments';
                Provider = "Lineas Orden Fijacion";
                SubPageLink = "Table ID" = const(Database::"Orden fijación"), "Line No." = field("Nº Reserva"), ID_Doc = field("Nº Orden");
            }
        }

    }
    actions
    {
        addlast(Processing)
        {
            action("Crear Tarea")
            {
                Image = TaskPage;
                ApplicationArea = All;
                Caption = 'Crear Tarea';
                trigger OnAction()
                var
                    TipoOrden: Label 'Vallas,Opis,Otros';
                    rDet: Record "Orden fijación";
                    Cab: Record "Cab Orden fijación";
                    Resource: Record "Resource";
                    Opcion: Option " ",Valla,Opi,Otros;
                    Usertask: Record "User Task";
                    Proyecto: Record "Job";
                    TipoIncidencia: Record "User Task Group";
                    Gtask: Codeunit "Gtask";
                    Procesos_GTask: Codeunit Procesos_GTask;
                    TM: Record "Tenant Media";
                    DoccAttach: Record "Document Attachment";
                    DoccAttachTask: Record "Document Attachment";
                    DoccAttach2: Record "Document Attachment";
                    DoccAttach3: Record "Document Attachment";
                    Outstr: OutStream;
                    RecRef: RecordRef;
                    InStr: InStream;
                    Imagenes: Record "Imagenes Orden fijación";
                    Det: Record "Orden fijación";
                    DetTemp: Record "Orden fijación" temporary;
                    im: Record "Imagenes Orden fijación";
                    Rep: Report "Etiqueta orden fijacion Opis";
                    Rep2: Report "Etiqueta fijacion soportes";
                    TempBlob: Codeunit "Temp Blob";
                    User: Record User;
                    EmailResponsable: Text;
                    EmailSupervisor: Text;
                    UserSetups: Record UsuariosGtask;
                    Responsable: Guid;
                    Supervisor: Guid;
                    ListaCorreos: Text;
                    DepartamentoTarea: Text;
                    ServicioTarea: Text;
                    Id: Integer;
                    UserTaskNew: Record "User Task";
                    Observaciones: Text;
                    ficheros: Record "Document Attachment";
                    IdDocPadre: Integer;
                    ArrayTareas: JsonArray;

                begin
                    UserSetups.ChangeCompany('Malla Publicidad');
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Format(Rec."Nº Orden"));
                    DoccAttach.DeleteAll();
                    Usertask.SetRange(OrdenFijacion, Rec."Nº Orden");
                    If Usertask.FindFirst() then
                        Error('Ya existe una tarea para esta orden');
                    UserSetups.SetRange(Departamento, 'TALLER');
                    UserSetups.FindFirst();
                    rDet.Setrange("Nº Orden", Rec."Nº Orden");
                    Opcion := Opcion::" ";
                    if Rec."Tipo soporte" = Rec."Tipo soporte"::Valla then Opcion := Opcion::Valla;
                    if Rec."Tipo soporte" = Rec."Tipo soporte"::OPI then Opcion := Opcion::Opi;
                    if Rec."Tipo soporte" = Rec."Tipo soporte"::Otros then Opcion := Opcion::Otros;
                    If (rDet.FindFirst()) and (Opcion = Opcion::" ") then begin
                        Resource.ChangeCompany(CompanyName);
                        if rDet.Empresa <> '' then Resource.ChangeCompany(rDet.Empresa);
                        Resource.Get(rDet."Nº Recurso");
                        Opcion := Opcion::" ";
                        If Resource."Tipo Recurso" in ['VALLA', 'VALLAS', 'P.PEATOAL'] then
                            Opcion := Opcion::Valla;
                        if Resource."Tipo Recurso" in ['OPI', 'OPIS', 'LUM1,5X1,1', 'OPI ROT.', 'PLANIMETRO', 'RELOJ'] then
                            Opcion := Opcion::Opi;
                        if Resource."Tipo Recurso" in ['INDICADOR', 'VPEATON', 'MEDIANERA'] then
                            Opcion := Opcion::Otros;
                    end;
                    if Opcion = Opcion::" " then
                        Opcion := StrMenu(TipoOrden, Opcion, 'Seleccione el tipo de tarea a crear');
                    Usertask.Init();
                    Proyecto.ChangeCompany(CompanyName);
                    if rDet.Empresa <> '' then Proyecto.ChangeCompany(rDet.Empresa);
                    Proyecto.Get(rDet."Nº Proyecto");

                    if Proyecto."Nombre Comercial" = Proyecto."Bill-to Name" then Proyecto."Nombre Comercial" := '';
                    UserTask.Validate(Title, Proyecto.Description);
                    UserTask.SetDescription('Fijación soportes ' + Rec."Nº proyecto" + ' del cliente ' + Proyecto."Bill-to Name" + ' ' + Proyecto."Nombre Comercial");
                    UserTask."Created By" := UserSecurityId();
                    UserTask.Validate("Created DateTime", CurrentDateTime);
                    Usertask."Start DateTime" := CreateDateTime(Rec."Fecha fijación", 080000T);
                    Usertask."Due DateTime" := CreateDateTime(Rec."Fecha fijación", 130000T);
                    if not TipoIncidencia.Get('FIJACION') then begin
                        TipoIncidencia.Init();
                        TipoIncidencia."Code" := 'FIJACION';
                        TipoIncidencia."Description" := 'Fijación';
                        TipoIncidencia.Insert();

                    end;
                    If Rec."Material Fijación" <> "Material de Fijación"::"Sin Especificar" then begin
                        TipoIncidencia.SetRange("Material Fijación", Rec."Material Fijación");
                        if not TipoIncidencia.FindFirst() then begin
                            TipoIncidencia.Init();

                            Case Rec."Material Fijación" Of
                                "Material de Fijación"::Lona:
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Lona';
                                        TipoIncidencia."Code" := 'FIJA_LONA';
                                    END;
                                "Material de Fijación"::Papel:
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Papel';
                                        TipoIncidencia."Code" := 'FIJA_PAPEL';
                                    END;
                                "Material de Fijación"::Vinilo:
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Vinilo';
                                        TipoIncidencia."Code" := 'FIJA_VINILO';
                                    END;
                                "Material de Fijación"::"Vinilo y lona":
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Vinilo';
                                        TipoIncidencia."Code" := 'FIJA_VINILO';
                                    END;
                                "Material de Fijación"::"Vinilo y papel":
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Vinilo';
                                        TipoIncidencia."Code" := 'FIJA_VINILO';
                                    END;

                            End;
                            TipoIncidencia.Insert();
                        end;

                    end else begin
                        If Rec."Tipo soporte" = Rec."Tipo soporte"::OPI then begin
                            TipoIncidencia.SetRange("Code", 'FIJA_OPIS');
                            If Not TipoIncidencia.FindFirst() then begin
                                TipoIncidencia.Init();
                                TipoIncidencia."Code" := 'FIJA_OPIS';
                                TipoIncidencia."Description" := 'Fijación Opis';
                                TipoIncidencia.Insert();
                            end;
                        end;
                        If Rec."Tipo soporte" = Rec."Tipo soporte"::OTROS then begin
                            TipoIncidencia.SetRange("Code", 'FIJA_OTROS');
                            If Not TipoIncidencia.FindFirst() then begin
                                TipoIncidencia.Init();
                                TipoIncidencia."Code" := 'FIJA_OTROS';
                                TipoIncidencia."Description" := 'Fijación Otros';
                                TipoIncidencia.Insert();
                            end;
                        end;
                    end;
                    User.Get(UserSecurityId());
                    DepartamentoTarea := 'TALLER';
                    ServicioTarea := 'TALLER';
                    Procesos_Gtask.DepartamentosPorCategoria(TipoIncidencia.Code, DepartamentoTarea, ServicioTarea);
                    Procesos_Gtask.DevuelveSupervisoryResponsable(Responsable, Supervisor, DepartamentoTarea, ServicioTarea, TipoIncidencia.Code, EmailResponsable, EmailSupervisor, User, UserTask, ListaCorreos);
                    UserSetups.Reset();
                    //UserTask.Validate("User Task Group Assigned To", 'FIJACION');
                    UserTask.Validate(Priority, Usertask.Priority::High);
                    UserTask.Validate("Object Type", Usertask."Object Type"::Page);
                    UserTask.Validate("Object ID", Page::"Ficha Orden Fijacion");
                    UserTask.Validate("Due DateTime", CreateDateTime(Rec."Fecha fijación", 080000T));
                    Usertask."Start DateTime" := CreateDateTime(Rec."Fecha fijación", 080000T);
                    Usertask."Due DateTime" := CreateDateTime(Rec."Fecha fijación", 130000T);
                    Usertask.Id_record := Rec.RecordId;
                    Usertask.OrdenFijacion := Rec."Nº Orden";
                    UserTask.Insert(true);
                    Usertask."No." := Format(Usertask.ID);
                    UserTask."Supervisor" := Supervisor;
                    UserTask."User Task Group Assigned To" := TipoIncidencia."Code";
                    UserTask."No." := Format(UserTask.ID);
                    // If not IsNullGuid(UserTask.Supervisor) then
                    //     UserTask."Created By" := Usertask.Supervisor;
                    Usertask.OrdenFijacion := Rec."Nº Orden";
                    Usertask.Departamento := CopyStr(DepartamentoTarea, 1, MaxStrLen(Usertask.Departamento));
                    Usertask.Servicio := CopyStr(ServicioTarea, 1, MaxStrLen(Usertask.Servicio));
                    Usertask."Job No." := Rec."Nº Proyecto";
                    Usertask.Modify();
                    DoccAttach2.SetRange("Table ID", Database::"Cab Orden fijación");
                    DoccAttach2.SetRange("Line No.", Rec."Nº Orden");
                    If DoccAttach2.FindFirst() then
                        repeat
                            DoccAttach := DoccAttach2;
                            DoccAttach."Table ID" := Database::"User Task";
                            DoccAttach."No." := Format(Rec."Nº Orden");
                            DoccAttach."Document Type" := DoccAttach."Document Type"::Vallas;
                            DoccAttach."Line No." := 0;
                            If DoccAttach.Insert() Then;
                        until DoccAttach2.Next() = 0;
                    //Inserto los report
                    If Opcion = Opcion::Valla then begin
                        imprimir(Imagenes, IdDocPadre, 'Valla', Usertask, rDet);
                        Det.Reset();
                        Det.SetRange("Nº Orden", Rec."Nº Orden");
                        If Det.FindFirst() Then
                            repeat
                                DetTemp := Det;
                                DetTemp.Insert;
                            until Det.Next() = 0;
                        Det.DeleteAll();
                        if DetTemp.FindFirst() then
                            repeat
                                Det.DeleteAll();
                                Det := DetTemp;
                                Det.Insert;
                                Clear(TempBlob);
                                Clear(Outstr);
                                Clear(RecRef);
                                TempBlob.CreateOutStream(Outstr);
                                Cab.SetRange("Nº Orden", Rec."Nº Orden");
                                RecRef.GetTable(Cab);
                                Clear(Rep2);
                                Observaciones := Rec.GetWorkDescription();
                                Rep2.CargaObservaciones(Observaciones, Rec."Título");
                                Rep2.SetTableView(Cab);
                                Rep2.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                                //Report.SaveAs(Report::"Etiqueta orden fijacion Vallas", '', ReportFormat::Pdf, Outstr, RecRef);
                                RecRef.Close();
                                Clear(RecRef);
                                RecRef.GetTable(Usertask);
                                RecRef.Get(Usertask.RecordId);
                                TempBlob.CreateInStream(InStr);
                                DoccAttach.Init();
                                DoccAttach."Table ID" := Database::"User Task";
                                DoccAttach."No." := Format(Rec."Nº Orden");
                                DoccAttach."Document Type" := DoccAttach."Document Type"::Quote;
                                DoccAttach."Line No." := Det."Nº Reserva";
                                DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '-' + Format(DetTemp."Nº Reserva") + '.pdf');
                            Until DetTemp.Next() = 0;
                        Det.DeleteAll();
                        DetTemp.Reset();
                        if DetTemp.FindFirst() then
                            repeat
                                Det := DetTemp;
                                Det.Insert;
                            Until DetTemp.Next() = 0;
                        //DoccAttach.Insert();

                    end;
                    if Opcion = Opcion::Opi then begin
                        imprimir(Imagenes, IdDocPadre,
                        'Opi', Usertask, rDet);
                        Det.Reset();
                        Det.SetRange("Nº Orden", Rec."Nº Orden");
                        If Det.FindFirst() Then
                            repeat
                                DetTemp := Det;
                                DetTemp.Insert;
                            until Det.Next() = 0;
                        Det.DeleteAll();
                        if DetTemp.FindFirst() then
                            repeat
                                Det.DeleteAll();
                                Det := DetTemp;
                                Det.Insert;
                                Clear(TempBlob);
                                Clear(Outstr);
                                Clear(RecRef);
                                TempBlob.CreateOutStream(Outstr);
                                Clear(Rep);
                                Observaciones := Rec.GetWorkDescription();
                                Imagenes.SetRange("Nº Orden", Rec."Nº Orden");
                                Imagenes.SetRange("Es Qr", false);
                                Imagenes.SetRange("Valla Fijada", false);
                                RecRef.GetTable(Imagenes);
                                im.SetRange("Nº Orden", DetTemp."Nº Orden");
                                im.SetRange("Nº Imagen", DetTemp."Nº Imagen");
                                im.SetRange("Valla Fijada", False);
                                Rep.SetTableView(im);
                                Rep.Filtra(DetTemp."Nº Orden", DetTemp."Nº Imagen");
                                Rep.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                                //Report.SaveAs(Report::"Etiqueta orden fijacion Vallas", '', ReportFormat::Pdf, Outstr, RecRef);
                                RecRef.Close();
                                Clear(RecRef);
                                RecRef.GetTable(Usertask);
                                RecRef.Get(Usertask.RecordId);
                                TempBlob.CreateInStream(InStr);
                                DoccAttach.Init();
                                DoccAttach."Table ID" := Database::"User Task";
                                DoccAttach."Document Type" := DoccAttach."Document Type"::Quote;
                                DoccAttach."No." := Format(Rec."Nº Orden");
                                DoccAttach."Line No." := Det."Nº Reserva";
                                DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '-' + Format(DetTemp."Nº Reserva") + '.pdf');
                            Until DetTemp.Next() = 0;
                        Det.DeleteAll();
                        DetTemp.Reset();
                        if DetTemp.FindFirst() then
                            repeat
                                Det := DetTemp;
                                Det.Insert;
                            Until DetTemp.Next() = 0;
                        //DoccAttach.Insert();
                        //tm.Delete();

                    end;
                    if Opcion = Opcion::Otros then begin
                        imprimir(Imagenes, IdDocPadre, 'Otros', Usertask, rDet);
                        Det.Reset();
                        Det.SetRange("Nº Orden", Rec."Nº Orden");
                        //DoccAttach.Insert();
                        If Det.FindFirst() Then
                            repeat
                                DetTemp := Det;
                                DetTemp.Insert;
                            until Det.Next() = 0;
                        Det.DeleteAll();
                        if DetTemp.FindFirst() then
                            repeat
                                Det.DeleteAll();
                                Det := DetTemp;
                                Det.Insert;
                                Clear(TempBlob);
                                Clear(Outstr);
                                Clear(RecRef);
                                TempBlob.CreateOutStream(Outstr);
                                Cab.SetRange("Nº Orden", Rec."Nº Orden");
                                RecRef.GetTable(Cab);
                                Resource.ChangeCompany(CompanyName);
                                if rDet.Empresa <> '' then Resource.ChangeCompany(rDet.Empresa);
                                Resource.GET(rDet."Nº Recurso");
                                Clear(Rep2);
                                Observaciones := Rec.GetWorkDescription();
                                Rep2.CargaObservaciones(Observaciones, Resource.Medidas + ' ' + Rec."Título");
                                Rep2.SetTableView(Cab);
                                Rep2.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                                RecRef.Close();
                                Clear(RecRef);
                                RecRef.GetTable(Usertask);
                                RecRef.Get(Usertask.RecordId);
                                TempBlob.CreateInStream(InStr);
                                DoccAttach.Init();
                                DoccAttach."Table ID" := Database::"User Task";
                                DoccAttach."No." := Format(Rec."Nº Orden");
                                DoccAttach."Document Type" := DoccAttach."Document Type"::Quote;
                                DoccAttach."Line No." := Det."Nº Reserva";
                                DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '-' + Format(DetTemp."Nº Reserva") + '.pdf');
                            Until DetTemp.Next() = 0;
                        Det.DeleteAll();
                        DetTemp.Reset();
                        if DetTemp.FindFirst() then
                            repeat
                                Det := DetTemp;
                                Det.Insert;
                            Until DetTemp.Next() = 0;
                        //DoccAttach.Insert();

                    end;
                    Commit();
                    Page.RunModal(Page::"User Task Card", UserTask);
                    iF UserTask.EliminarTarea then begin
                        UserTask.Get(UserTask.ID);
                        Commit();
                        If Confirm('¿Desea borrar la tarea?') then begin
                            UserTask.Delete();
                            exit;
                        end;
                    end;

                    Commit();
                    UserTask.Get(UserTask.ID);
                    Id := UserTask.ID;
                    //If Opcion <> Opcion::Opi Then begin
                    DoccAttach.Reset();
                    rDet.Reset;
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Usertask."No.");
                    DoccAttach.SetRange("Document Type", 0);
                    DoccAttach.SetFilter("Line No.", '<>%1', 0);
                    If DoccAttach.Count = 0 Then DoccAttach.SetRange("No.", Format(Rec."Nº Orden"));
                    Message('Se generarán %1 tareas de fijación', DoccAttach.Count);
                    If DoccAttach.FindFirst() then
                        repeat

                            rDet.Reset();
                            rDet.SetRange("Nº Orden", Rec."Nº Orden");
                            rDet.SetRange("Nº Reserva", DoccAttach."Line No.");
                            rDet.FindFirst();
                            Resource.ChangeCompany(CompanyName);
                            Proyecto.ChangeCompany(CompanyName);
                            if rDet.Empresa <> '' then Resource.ChangeCompany(rDet.Empresa);
                            if rDet.Empresa <> '' then Proyecto.ChangeCompany(rDet.Empresa);
                            Proyecto.Get(rDet."Nº Proyecto");
                            Resource.Get(rDet."Nº Recurso");
                            UserTaskNew.FindLast();
                            Id := UserTaskNew.ID + 1;
                            UserTaskNew := Usertask;
                            UsertaskNew.Id := Id;
                            UsertaskNew."Parent ID" := UserTask.Id;
                            UserTaskNew.Insert();
                            UserTaskNew.Get(ID);
                            UserTaskNew.Title := Copystr('Fijación ' + Resource.Name + ' ' + Usertask.Title, 1, MaxStrLen(UserTaskNew.Title));
                            UserTaskNew.SetDescription('Fijación ' + Resource.Name + ' nº ' + Resource."No." + ' del proyecto ' + rDet."Nº proyecto" + ' del cliente ' + Proyecto."Bill-to Name" + ' ' + Proyecto."Nombre Comercial");
                            If Opcion = Opcion::Opi then begin
                                UserTaskNew.fastPhoto := true;
                                UserTaskNew.Resource := Resource."No.";
                            end;
                            if rDet.Empresa <> '' then
                                UserTaskNew.EmpresaTarea := rDet.Empresa
                            else
                                UserTaskNew.EmpresaTarea := CompanyName;
                            Usertasknew.Reserva := DoccAttach."Line No.";
                            UserTaskNew."Job No." := Proyecto."No.";
                            UserTaskNew."No." := Format(UsertaskNew.ID);
                            UserTaskNew.Estado := UserTask.Estado::Pendiente;
                            UserTaskNew.Modify();
                            Clear(Gtask);
                            DoccAttachTask := DoccAttach;
                            DoccAttachTask."No." := UsertaskNew."No.";
                            DoccAttachTask.Insert();
                            AdjuntarPlan(UserTaskNew);
                        //Generar Una vez Revisadas las tareas
                        //Gtask.CrearTareaFijacion(Rec, UsertaskNew);
                        until DoccAttach.Next() = 0;
                    Commit();
                    UserTaskNew.SetRange(OrdenFijacion, Rec."Nº Orden");
                    UserTaskNew.SetFilter(Reserva, '<>%1', 0);
                    Message('Se han generado %1 tareas de fijación', UserTaskNew.Count);
                    Page.RunModal(Page::"User Task List", UsertaskNew);
                    Commit();
                    Clear(ArrayTareas);
                    If UserTaskNew.FindFirst() Then
                        repeat
                            Gtask.AddTareaFijacion(Rec, UsertaskNew, Opcion, false, ArrayTareas);
                        until UserTaskNew.Next() = 0;
                    Gtask.CrearTareaFijacionArray(Rec, ArrayTareas);

                    // end else begin
                    //     Clear(Gtask);
                    //     Gtask.CrearTareaFijacion(Rec, Usertask);
                    // end;
                    DoccAttach.Reset();
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Usertask."No.");
                    DoccAttach.SetRange("Document Type", 0);
                    DoccAttach.SetFilter("Line No.", '<>%1', 0);
                    //If Opcion <> Opcion::Opi then
                    DoccAttach.DeleteAll(true);
                    DoccAttach.Reset();
                    Procesos_Gtask.Email(UserTask, EmailResponsable, EmailSupervisor);
                    DoccAttach.Reset();
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetFilter("Document Type", '<>%1', 0);
                    DoccAttach.SetRange(Id, IdDocPadre);
                    if not DoccAttach.FindFirst() then begin
                        DoccAttachTemp.FindFirst();
                        repeat
                            DoccAttach := DoccAttachTemp;
                            If DoccAttach.Insert() then;
                        until DoccAttachTemp.Next() = 0;
                    end;
                    ficheros.SetRange("Table ID", Database::"User Task");
                    ficheros.SetFilter("Document Type", '>%1', 0);
                    ficheros.SetRange(Id, IdDocPadre);
                    If not ficheros.FindLast() then begin
                        // si no hay adjunto, vuelve a generar el pdf y, lo adjunta a la rtarea
                        ficheros := DoccAttachTemp;
                        If ficheros.insert() then;
                        Commit();
                    end;
                    EnviaCorreo(Usertask, true, '', false
                    , 'Tarea Fijación ' + Proyecto.Description,
                    EmailResponsable, EmailSupervisor, ListaCorreos,
                    'julian@malla.es;xcastell@malla.es;andreuserra@malla.es;lllompart@malla.es', User."Full Name", IdDocPadre);
                    //If Opcion <> 2 then 
                    Usertask.Delete();
                    UserTaskNew.Reset();
                    UserTaskNew.SetRange("Parent ID", UserTask.Id);
                    UserTaskNew.ModifyAll("Parent ID", 0, false);
                    Det.Reset();
                    Det.SetRange("Nº Orden", Rec."Nº Orden");
                    det.ModifyAll("Tiene Task", true);


                end;
            }
            action("Crear Tarea Retirada")
            {
                Image = TaskPage;
                ApplicationArea = All;
                Caption = 'Crear Tarea Retirada';
                trigger OnAction()
                var
                    TipoOrden: Label 'Vallas,Opis,Otros';
                    rDet: Record "Orden fijación";
                    Cab: Record "Cab Orden fijación";
                    Resource: Record "Resource";
                    Opcion: Option " ",Valla,Opi,Otros;
                    Usertask: Record "User Task";
                    Proyecto: Record "Job";
                    TipoIncidencia: Record "User Task Group";
                    Gtask: Codeunit "Gtask";
                    Procesos_GTask: Codeunit Procesos_GTask;
                    TM: Record "Tenant Media";
                    DoccAttach: Record "Document Attachment";
                    DoccAttachTask: Record "Document Attachment";
                    DoccAttach2: Record "Document Attachment";
                    Outstr: OutStream;
                    RecRef: RecordRef;
                    InStr: InStream;
                    Imagenes: Record "Imagenes Orden fijación";
                    Det: Record "Orden fijación";
                    DetTemp: Record "Orden fijación" temporary;
                    im: Record "Orden fijación";
                    Rep: Report "Retirada fijacion Soportes";
                    TempBlob: Codeunit "Temp Blob";
                    User: Record User;
                    EmailResponsable: Text;
                    EmailSupervisor: Text;
                    UserSetups: Record UsuariosGtask;
                    Responsable: Guid;
                    Supervisor: Guid;
                    ListaCorreos: Text;
                    DepartamentoTarea: Text;
                    ServicioTarea: Text;
                    Id: Integer;
                    UserTaskNew: Record "User Task";
                    UserTaskOld: Record "User Task";
                    Observaciones: Text;
                    IdBorrar: RecordId;
                    a: Integer;
                    ficheros: Record "Document Attachment";
                    IdDocPadre: Integer;
                    LineNoVallas: Integer;
                begin
                    a := 1;
                    UserSetups.ChangeCompany('Malla Publicidad');
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Format(Rec."Nº Orden"));
                    DoccAttach.DeleteAll();
                    UserSetups.SetRange(Departamento, 'TALLER');
                    UserSetups.FindFirst();
                    rDet.Setrange("Nº Orden", Rec."Nº Orden");
                    Cab.SetRange("Nº Orden", Rec."Nº Orden");
                    rdet.SetRange(Retirada, true);
                    If not rDet.FindSet() then Error('Debe imprimir primero la orden de retirada');
                    rDet.ModifyAll(Retirar, true);
                    rdet.SetRange(Retirada);
                    If not rDet.FindSet() then Error('Hay algun dato incorrecto, contacte con Informática');
                    Usertask.Init();
                    Proyecto.ChangeCompany(CompanyName);
                    if rDet.Empresa <> '' then Proyecto.ChangeCompany(rDet.Empresa);
                    Proyecto.Get(rDet."Nº proyecto");
                    if Proyecto."Nombre Comercial" = Proyecto."Bill-to Name" then Proyecto."Nombre Comercial" := '';
                    UserTask.Validate(Title, Proyecto.Description);
                    UserTask.SetDescription('Retirada soportes ' + Rec."Nº proyecto" + ' del cliente ' + Proyecto."Bill-to Name" + ' ' + Proyecto."Nombre Comercial");
                    UserTask."Created By" := UserSecurityId();
                    UserTask.Validate("Created DateTime", CurrentDateTime);
                    Usertask."Start DateTime" := CreateDateTime(Rec."Fecha fijación", 080000T);
                    Usertask."Due DateTime" := CreateDateTime(Rec."Fecha fijación", 130000T);
                    if not TipoIncidencia.Get('FIJACION') then begin
                        TipoIncidencia.Init();
                        TipoIncidencia."Code" := 'FIJACION';
                        TipoIncidencia."Description" := 'Fijación';
                        TipoIncidencia.Insert();

                    end;
                    If Rec."Material Fijación" <> "Material de Fijación"::"Sin Especificar" then begin
                        TipoIncidencia.SetRange("Material Fijación", Rec."Material Fijación");
                        if not TipoIncidencia.FindFirst() then begin
                            TipoIncidencia.Init();

                            Case Rec."Material Fijación" Of
                                "Material de Fijación"::Lona:
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Lona';
                                        TipoIncidencia."Code" := 'FIJA_LONA';
                                    END;
                                "Material de Fijación"::Papel:
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Papel';
                                        TipoIncidencia."Code" := 'FIJA_PAPEL';
                                    END;
                                "Material de Fijación"::Vinilo:
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Vinilo';
                                        TipoIncidencia."Code" := 'FIJA_VINILO';
                                    END;
                                "Material de Fijación"::"Vinilo y lona":
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Vinilo';
                                        TipoIncidencia."Code" := 'FIJA_VINILO';
                                    END;
                                "Material de Fijación"::"Vinilo y papel":
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Vinilo';
                                        TipoIncidencia."Code" := 'FIJA_VINILO';
                                    END;

                            End;
                            TipoIncidencia.Insert();
                        end;

                    end else begin
                        If Rec."Tipo soporte" = Rec."Tipo soporte"::OPI then begin
                            TipoIncidencia.SetRange("Code", 'FIJA_OPIS');
                            If Not TipoIncidencia.FindFirst() then begin
                                TipoIncidencia.Init();
                                TipoIncidencia."Code" := 'FIJA_OPIS';
                                TipoIncidencia."Description" := 'Fijación Opis';
                                TipoIncidencia.Insert();
                            end;
                        end;
                        If Rec."Tipo soporte" = Rec."Tipo soporte"::OTROS then begin
                            TipoIncidencia.SetRange("Code", 'FIJA_OTROS');
                            If Not TipoIncidencia.FindFirst() then begin
                                TipoIncidencia.Init();
                                TipoIncidencia."Code" := 'FIJA_OTROS';
                                TipoIncidencia."Description" := 'Fijación Otros';
                                TipoIncidencia.Insert();
                            end;
                        end;
                    end;
                    User.Get(UserSecurityId());
                    DepartamentoTarea := 'TALLER';
                    ServicioTarea := 'TALLER';
                    Procesos_Gtask.DepartamentosPorCategoria(TipoIncidencia.Code, DepartamentoTarea, ServicioTarea);
                    Procesos_Gtask.DevuelveSupervisoryResponsable(Responsable, Supervisor, DepartamentoTarea, ServicioTarea, TipoIncidencia.Code, EmailResponsable, EmailSupervisor, User, UserTask, ListaCorreos);
                    UserSetups.Reset();
                    //UserTask.Validate("User Task Group Assigned To", 'FIJACION');
                    UserTask.Validate(Priority, Usertask.Priority::High);
                    UserTask.Validate("Object Type", Usertask."Object Type"::Page);
                    UserTask.Validate("Object ID", Page::"Ficha Orden Fijacion");
                    UserTask.Validate("Due DateTime", CreateDateTime(Rec."Fecha fijación", 080000T));
                    Usertask."Start DateTime" := CreateDateTime(Rec."Fecha fijación", 080000T);
                    Usertask."Due DateTime" := CreateDateTime(Rec."Fecha fijación", 130000T);
                    Usertask.Id_record := Rec.RecordId;
                    Usertask.OrdenFijacion := Rec."Nº Orden";
                    Usertask.OrdenRetirada := true;
                    UserTask.Insert(true);
                    IdBorrar := Usertask.RecordId;
                    Usertask."No." := Format(Usertask.ID);
                    UserTask."Supervisor" := Supervisor;
                    UserTask."User Task Group Assigned To" := TipoIncidencia."Code";
                    UserTask."No." := Format(UserTask.ID);
                    // If not IsNullGuid(UserTask.Supervisor) then
                    //     UserTask."Created By" := Usertask.Supervisor;
                    Usertask.OrdenFijacion := Rec."Nº Orden";
                    Usertask.Departamento := CopyStr(DepartamentoTarea, 1, MaxStrLen(Usertask.Departamento));
                    Usertask.Servicio := CopyStr(ServicioTarea, 1, MaxStrLen(Usertask.Servicio));
                    Usertask."Job No." := Rec."Nº Proyecto";
                    Usertask.Modify();
                    DoccAttach.Init();
                    DoccAttach."Table ID" := Database::"User Task";
                    DoccAttach."No." := Format(Usertask.ID);
                    DoccAttach."Line No." := 0;
                    rDet.FindSet();
                    cAB.SetRange("Nº oRden", rDet."Nº Orden");
                    //UserTaskOld.SetRange(OrdenFijacion, rDet."Nº Orden");
                    //UserTaskOld.SetRange(OrdenRetirada, true);
                    //UserTaskOld.SetRange(Reserva, rDet."Nº Reserva");
                    //if not UserTaskOld.FindSet() Then begin
                    rep.SetTableView(Cab);
                    DoccAttach.Init();
                    DoccAttach."Table ID" := Database::"User Task";
                    DoccAttach."No." := Format(Rec."Nº Orden");
                    DoccAttach."Line No." := 0;
                    DoccAttach."Document Type" := DoccAttach."Document Type"::Vallas;

                    Clear(TM);

                    TM.Init();
                    TM.ID := CreateGuid();
                    TM.Description := StrSubstNo('Signature %1', format(CurrentDateTime));
                    TM."Mime Type" := 'Pdf/pdf';
                    TM."Company Name" := COMPANYNAME;
                    TM."File Name" := TM.Description + '.pdf';
                    TM.Height := 250;
                    TM.Width := 250;
                    TM.CalcFields(Content);
                    TM.Content.CreateOutStream(Outstr);
                    Clear(RecRef);
                    clear(Rep);
                    RecRef.GetTable(Cab);
                    Rep.CargaObservaciones(Proyecto.Description, Resource.Medidas);
                    Rep.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                    TM.Insert();
                    tm.CalcFields(Content);
                    Tm.Content.CreateInStream(InStr);
                    Clear(RecRef);
                    RecRef.GetTable(Usertask);
                    RecRef.Get(Usertask.RecordId);
                    DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '.pdf');
                    IdDocPadre := DoccAttach.Id;
                    //DoccAttach.Insert();
                    RecRef.Close();
                    tm.Delete();
                    //end;

                    Det.Reset();
                    Det.SetRange("Nº Orden", Rec."Nº Orden");
                    Det.SetRange(Retirar, true);
                    If Det.FindFirst() Then
                        repeat
                            DetTemp := Det;
                            UserTaskOld.SetRange(OrdenFijacion, rDet."Nº Orden");
                            UserTaskOld.SetRange(OrdenRetirada, true);
                            UserTaskOld.SetRange(Reserva, Det."Nº Reserva");
                            if not UserTaskOld.FindSet() Then
                                DetTemp.Insert;
                        until Det.Next() = 0;
                    a := 0;
                    if DetTemp.FindFirst() then
                        repeat
                            a += 1;
                            Clear(TempBlob);
                            Clear(Outstr);
                            Clear(RecRef);
                            TempBlob.CreateOutStream(Outstr);
                            Clear(Rep);
                            Observaciones := Rec.GetWorkDescription();
                            Imagenes.SetRange("Nº Orden", Rec."Nº Orden");
                            Imagenes.SetRange("Es Qr", false);
                            Imagenes.SetRange("Valla Fijada", False);

                            im.SetRange("Nº Reserva", a);
                            RecRef.GetTable(Cab);
                            Rep.SetTableView(IM);
                            Rep.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                            //Report.SaveAs(Report::"Etiqueta orden fijacion Vallas", '', ReportFormat::Pdf, Outstr, RecRef);
                            RecRef.Close();
                            Clear(RecRef);
                            RecRef.GetTable(Usertask);
                            RecRef.Get(Usertask.RecordId);
                            TempBlob.CreateInStream(InStr);
                            If DoccAttach.Get(Database::"User Task", Format(Usertask.iD), DoccAttach."Document Type"::Quote, Det."Nº Reserva", Det."Nº Reserva")
                            Then
                                DoccAttach.Delete;
                            DoccAttach.Init();
                            DoccAttach."Document Type" := DoccAttach."Document Type"::Quote;
                            DoccAttach."Table ID" := Database::"User Task";
                            DoccAttach."No." := Format(Usertask.Id);
                            DoccAttach."Line No." := DetTemp."Nº Reserva";
                            DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '-R' + Format(DetTemp."Nº Reserva") + '.pdf');

                        Until DetTemp.Next() = 0;
                    Det.ModifyAll(Retirada, true);
                    Det.ModifyAll(Retirar, false);

                    Commit();
                    Page.RunModal(Page::"User Task Card", UserTask);
                    iF UserTask.EliminarTarea then begin
                        UserTask.Get(UserTask.ID);
                        Commit();
                        If Confirm('¿Desea borrar la tarea?') then begin
                            UserTask.Delete();
                            exit;
                        end;
                    end;

                    Commit();
                    UserTask.Get(UserTask.ID);
                    Id := UserTask.ID;
                    //If Opcion <> Opcion::Opi Then begin
                    DoccAttach.Reset();
                    rDet.Reset;
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Format(Usertask.Id));
                    DoccAttach.SetFilter("Line No.", '<>%1', 0);
                    DoccAttach.SetRange(DoccAttach."Document Type", DoccAttach."Document Type"::Quote);
                    Message('Se generarán %1 tareas de retirada', DoccAttach.Count);
                    If DoccAttach.FindFirst() then
                        repeat
                            rDet.SetRange("Nº Orden", Rec."Nº Orden");
                            rDet.SetRange("Nº Reserva", DoccAttach."Line No.");
                            If Not rDet.FindFirst() then rDet.Init;
                            Resource.ChangeCompany(CompanyName);
                            if rDet.Empresa <> '' then Resource.ChangeCompany(rDet.Empresa);
                            If not Resource.Get(rDet."Nº Recurso") then Resource.iNit();
                            UserTaskNew.FindLast();
                            Id := UserTaskNew.ID + 1;
                            UserTaskNew := Usertask;
                            UsertaskNew.Id := Id;
                            UserTaskNew.Insert();
                            If Opcion = Opcion::Opi then begin
                                UserTaskNew.fastPhoto := true;
                                UserTaskNew.Resource := Resource."No.";
                            end;
                            UserTaskNew.Get(ID);
                            UserTaskNew.Title := Copystr('Retirada ' + Resource.Name + ' ' + Usertask.Title, 1, MaxStrLen(UserTaskNew.Title));
                            UserTaskNew.SetDescription('Retirada ' + Resource.Name + ' nº ' + Resource."No." + ' del proyecto ' + Rec."Nº proyecto" + ' del cliente ' + Proyecto."Bill-to Name" + ' ' + Proyecto."Nombre Comercial");
                            Usertasknew.Reserva := DoccAttach."Line No.";
                            UserTaskNew."No." := Format(UsertaskNew.ID);
                            UserTaskNew.Estado := UserTask.Estado::Pendiente;
                            UserTaskNew.Modify();
                            Clear(Gtask);
                            DoccAttachTask := DoccAttach;
                            DoccAttachTask."No." := UsertaskNew."No.";
                            DoccAttachTask.Insert();
                            AdjuntarPlan(UserTaskNew);
                        //Generar Una vez Revisadas las tareas
                        //Gtask.CrearTareaFijacion(Rec, UsertaskNew);
                        until DoccAttach.Next() = 0;
                    Commit();
                    UserTaskNew.SetRange(OrdenFijacion, Rec."Nº Orden");
                    UserTaskNew.SetFilter(Reserva, '<>%1', 0);
                    Message('Se han generado %1 tareas de retirada', DoccAttach.Count);
                    Page.RunModal(Page::"User Task List", UsertaskNew);
                    If UserTaskNew.FindFirst() Then
                        repeat
                            Gtask.CrearTareaFijacion(Rec, UsertaskNew, Opcion, true);
                        until UserTaskNew.Next() = 0;

                    // end else begin
                    //     Clear(Gtask);
                    //     Gtask.CrearTareaFijacion(Rec, Usertask);
                    // end;
                    DoccAttach.Reset();
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Usertask."No.");
                    DoccAttach.SetFilter("Line No.", '<>%1', 0);
                    DoccAttach.SetRange(DoccAttach."Document Type", DoccAttach."Document Type"::Quote);
                    //If Opcion <> Opcion::Opi then
                    DoccAttach.DeleteAll(true);
                    DoccAttach.Reset();
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Usertask."No.");
                    DoccAttach.SetRange("Document Type", DoccAttach."Document Type"::Vallas);
                    DoccAttach.SetRange(Id, IdDocPadre);
                    If not DoccAttach.FindFirst() then begin
                        // No recrear fila con el mismo Id (ya creada en SaveAttachment ~712): solo PDF + siguiente Nº línea Vallas
                        LineNoVallas := ProximaLineaDocumentoAdjuntoVallasUserTask(Usertask."No.");
                        cAB.SetRange("Nº oRden", Rec."Nº Orden");
                        rep.SetTableView(Cab);
                        DoccAttach.Init();
                        DoccAttach."Table ID" := Database::"User Task";
                        DoccAttach."No." := Usertask."No.";
                        DoccAttach."Document Type" := DoccAttach."Document Type"::Vallas;
                        DoccAttach."Line No." := LineNoVallas;
                        Clear(TM);
                        TM.Init();
                        TM.ID := CreateGuid();
                        TM.Description := StrSubstNo('Signature %1', format(CurrentDateTime));
                        TM."Mime Type" := 'Pdf/pdf';
                        TM."Company Name" := COMPANYNAME;
                        TM."File Name" := TM.Description + '.pdf';
                        TM.Height := 250;
                        TM.Width := 250;
                        TM.CalcFields(Content);
                        TM.Content.CreateOutStream(Outstr);
                        Clear(RecRef);
                        clear(Rep);
                        RecRef.GetTable(Cab);
                        Rep.CargaObservaciones(Proyecto.Description, Resource.Medidas);
                        Rep.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                        TM.Insert();
                        tm.CalcFields(Content);
                        Tm.Content.CreateInStream(InStr);
                        Clear(RecRef);
                        RecRef.GetTable(Usertask);
                        RecRef.Get(Usertask.RecordId);
                        DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '.pdf');
                        IdDocPadre := DoccAttach.Id;
                        RecRef.Close();
                        tm.Delete();
                    end;
                    DoccAttach.Reset();
                    Procesos_Gtask.Email(UserTask, EmailResponsable, EmailSupervisor);
                    ficheros.Reset();
                    ficheros.SetRange("Table ID", Database::"User Task");
                    ficheros.SetRange("No.", UserTask."No.");
                    ficheros.SetRange("Document Type", ficheros."Document Type"::Vallas);
                    ficheros.SetRange(Id, IdDocPadre);
                    if not ficheros.FindFirst() then begin
                        LineNoVallas := ProximaLineaDocumentoAdjuntoVallasUserTask(UserTask."No.");
                        ficheros.Init();
                        ficheros."Table ID" := Database::"User Task";
                        ficheros."No." := UserTask."No.";
                        ficheros."Line No." := LineNoVallas;
                        ficheros."Document Type" := ficheros."Document Type"::Vallas;

                        Clear(TM);

                        TM.Init();
                        TM.ID := CreateGuid();
                        TM.Description := StrSubstNo('Signature %1', format(CurrentDateTime));
                        TM."Mime Type" := 'Pdf/pdf';
                        TM."Company Name" := COMPANYNAME;
                        TM."File Name" := TM.Description + '.pdf';
                        TM.Height := 250;
                        TM.Width := 250;
                        TM.CalcFields(Content);
                        TM.Content.CreateOutStream(Outstr);
                        Clear(RecRef);
                        clear(Rep);
                        RecRef.GetTable(Cab);
                        Rep.CargaObservaciones(Proyecto.Description, Resource.Medidas);
                        Rep.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                        TM.Insert();
                        tm.CalcFields(Content);
                        Tm.Content.CreateInStream(InStr);
                        Clear(RecRef);
                        RecRef.GetTable(Usertask);
                        RecRef.Get(Usertask.RecordId);
                        ficheros.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '.pdf');
                        IdDocPadre := ficheros.Id;
                        RecRef.Close();
                        tm.Delete();
                    end;

                    EnviaCorreo(Usertask, true, '', false, 'Tarea Retirada ' + Proyecto.Description, EmailResponsable, EmailSupervisor, ListaCorreos, 'julian@malla.es;xcastell@malla.es;andreuserra@malla.es;lllompart@malla.es', User."Full Name", IdDocPadre);
                    //If Opcion <> 2 then 
                    Usertask.Delete();
                    Usertask.Reset();
                    If Usertask.Get(IdBorrar) Then UserTask.Delete();
                end;
            }
            action("Crear Tarea Old")
            {
                Image = TaskPage;
                ApplicationArea = All;
                Caption = 'Crear Tarea Antiguo';
                trigger OnAction()
                var
                    TipoOrden: Label 'Vallas,Opis,Otros';
                    rDet: Record "Orden fijación";
                    Cab: Record "Cab Orden fijación";
                    Resource: Record "Resource";
                    Opcion: Option " ",Valla,Opi,Otros;
                    Usertask: Record "User Task";
                    Proyecto: Record "Job";
                    TipoIncidencia: Record "User Task Group";
                    Gtask: Codeunit "Gtask";
                    Procesos_GTask: Codeunit Procesos_GTask;
                    TM: Record "Tenant Media";
                    DoccAttach: Record "Document Attachment";
                    DoccAttachTask: Record "Document Attachment";
                    DoccAttach2: Record "Document Attachment";
                    DoccAttach3: Record "Document Attachment";
                    Outstr: OutStream;
                    RecRef: RecordRef;
                    InStr: InStream;
                    Imagenes: Record "Imagenes Orden fijación";
                    Det: Record "Orden fijación";
                    DetTemp: Record "Orden fijación" temporary;
                    im: Record "Imagenes Orden fijación";
                    Rep: Report "Etiqueta orden fijacion Opis";
                    Rep2: Report "Etiqueta fijacion soportes";
                    TempBlob: Codeunit "Temp Blob";
                    User: Record User;
                    EmailResponsable: Text;
                    EmailSupervisor: Text;
                    UserSetups: Record UsuariosGtask;
                    Responsable: Guid;
                    Supervisor: Guid;
                    ListaCorreos: Text;
                    DepartamentoTarea: Text;
                    ServicioTarea: Text;
                    Id: Integer;
                    UserTaskNew: Record "User Task";
                    Observaciones: Text;
                    ficheros: Record "Document Attachment";
                    IdDocPadre: Integer;

                begin
                    UserSetups.ChangeCompany('Malla Publicidad');
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Format(Rec."Nº Orden"));
                    DoccAttach.DeleteAll();
                    Usertask.SetRange(OrdenFijacion, Rec."Nº Orden");
                    If Usertask.FindFirst() then
                        Error('Ya existe una tarea para esta orden');
                    UserSetups.SetRange(Departamento, 'TALLER');
                    UserSetups.FindFirst();
                    rDet.Setrange("Nº Orden", Rec."Nº Orden");
                    Opcion := Opcion::" ";
                    if Rec."Tipo soporte" = Rec."Tipo soporte"::Valla then Opcion := Opcion::Valla;
                    if Rec."Tipo soporte" = Rec."Tipo soporte"::OPI then Opcion := Opcion::Opi;
                    if Rec."Tipo soporte" = Rec."Tipo soporte"::Otros then Opcion := Opcion::Otros;
                    If (rDet.FindFirst()) and (Opcion = Opcion::" ") then begin
                        Resource.ChangeCompany(CompanyName);
                        if rDet.Empresa <> '' then Resource.ChangeCompany(rDet.Empresa);
                        Resource.Get(rDet."Nº Recurso");
                        Opcion := Opcion::" ";
                        If Resource."Tipo Recurso" in ['VALLA', 'VALLAS', 'P.PEATOAL'] then
                            Opcion := Opcion::Valla;
                        if Resource."Tipo Recurso" in ['OPI', 'OPIS', 'LUM1,5X1,1', 'OPI ROT.', 'PLANIMETRO', 'RELOJ'] then
                            Opcion := Opcion::Opi;
                        if Resource."Tipo Recurso" in ['INDICADOR', 'VPEATON', 'MEDIANERA'] then
                            Opcion := Opcion::Otros;
                    end;
                    if Opcion = Opcion::" " then
                        Opcion := StrMenu(TipoOrden, Opcion, 'Seleccione el tipo de tarea a crear');
                    Usertask.Init();
                    Proyecto.ChangeCompany(CompanyName);
                    if rDet.Empresa <> '' then Proyecto.ChangeCompany(rDet.Empresa);
                    Proyecto.Get(rDet."Nº Proyecto");

                    if Proyecto."Nombre Comercial" = Proyecto."Bill-to Name" then Proyecto."Nombre Comercial" := '';
                    UserTask.Validate(Title, Proyecto.Description);
                    UserTask.SetDescription('Fijación soportes ' + Rec."Nº proyecto" + ' del cliente ' + Proyecto."Bill-to Name" + ' ' + Proyecto."Nombre Comercial");
                    UserTask."Created By" := UserSecurityId();
                    UserTask.Validate("Created DateTime", CurrentDateTime);
                    Usertask."Start DateTime" := CreateDateTime(Rec."Fecha fijación", 080000T);
                    Usertask."Due DateTime" := CreateDateTime(Rec."Fecha fijación", 130000T);
                    if not TipoIncidencia.Get('FIJACION') then begin
                        TipoIncidencia.Init();
                        TipoIncidencia."Code" := 'FIJACION';
                        TipoIncidencia."Description" := 'Fijación';
                        TipoIncidencia.Insert();

                    end;
                    If Rec."Material Fijación" <> "Material de Fijación"::"Sin Especificar" then begin
                        TipoIncidencia.SetRange("Material Fijación", Rec."Material Fijación");
                        if not TipoIncidencia.FindFirst() then begin
                            TipoIncidencia.Init();

                            Case Rec."Material Fijación" Of
                                "Material de Fijación"::Lona:
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Lona';
                                        TipoIncidencia."Code" := 'FIJA_LONA';
                                    END;
                                "Material de Fijación"::Papel:
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Papel';
                                        TipoIncidencia."Code" := 'FIJA_PAPEL';
                                    END;
                                "Material de Fijación"::Vinilo:
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Vinilo';
                                        TipoIncidencia."Code" := 'FIJA_VINILO';
                                    END;
                                "Material de Fijación"::"Vinilo y lona":
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Vinilo';
                                        TipoIncidencia."Code" := 'FIJA_VINILO';
                                    END;
                                "Material de Fijación"::"Vinilo y papel":
                                    begin
                                        TipoIncidencia."Description" := 'Fijación Vinilo';
                                        TipoIncidencia."Code" := 'FIJA_VINILO';
                                    END;

                            End;
                            TipoIncidencia.Insert();
                        end;

                    end else begin
                        If Rec."Tipo soporte" = Rec."Tipo soporte"::OPI then begin
                            TipoIncidencia.SetRange("Code", 'FIJA_OPIS');
                            If Not TipoIncidencia.FindFirst() then begin
                                TipoIncidencia.Init();
                                TipoIncidencia."Code" := 'FIJA_OPIS';
                                TipoIncidencia."Description" := 'Fijación Opis';
                                TipoIncidencia.Insert();
                            end;
                        end;
                        If Rec."Tipo soporte" = Rec."Tipo soporte"::OTROS then begin
                            TipoIncidencia.SetRange("Code", 'FIJA_OTROS');
                            If Not TipoIncidencia.FindFirst() then begin
                                TipoIncidencia.Init();
                                TipoIncidencia."Code" := 'FIJA_OTROS';
                                TipoIncidencia."Description" := 'Fijación Otros';
                                TipoIncidencia.Insert();
                            end;
                        end;
                    end;
                    User.Get(UserSecurityId());
                    DepartamentoTarea := 'TALLER';
                    ServicioTarea := 'TALLER';
                    Procesos_Gtask.DepartamentosPorCategoria(TipoIncidencia.Code, DepartamentoTarea, ServicioTarea);
                    Procesos_Gtask.DevuelveSupervisoryResponsable(Responsable, Supervisor, DepartamentoTarea, ServicioTarea, TipoIncidencia.Code, EmailResponsable, EmailSupervisor, User, UserTask, ListaCorreos);
                    UserSetups.Reset();
                    //UserTask.Validate("User Task Group Assigned To", 'FIJACION');
                    UserTask.Validate(Priority, Usertask.Priority::High);
                    UserTask.Validate("Object Type", Usertask."Object Type"::Page);
                    UserTask.Validate("Object ID", Page::"Ficha Orden Fijacion");
                    UserTask.Validate("Due DateTime", CreateDateTime(Rec."Fecha fijación", 080000T));
                    Usertask."Start DateTime" := CreateDateTime(Rec."Fecha fijación", 080000T);
                    Usertask."Due DateTime" := CreateDateTime(Rec."Fecha fijación", 130000T);
                    Usertask.Id_record := Rec.RecordId;
                    Usertask.OrdenFijacion := Rec."Nº Orden";
                    UserTask.Insert(true);
                    Usertask."No." := Format(Usertask.ID);
                    UserTask."Supervisor" := Supervisor;
                    UserTask."User Task Group Assigned To" := TipoIncidencia."Code";
                    UserTask."No." := Format(UserTask.ID);
                    // If not IsNullGuid(UserTask.Supervisor) then
                    //     UserTask."Created By" := Usertask.Supervisor;
                    Usertask.OrdenFijacion := Rec."Nº Orden";
                    Usertask.Departamento := CopyStr(DepartamentoTarea, 1, MaxStrLen(Usertask.Departamento));
                    Usertask.Servicio := CopyStr(ServicioTarea, 1, MaxStrLen(Usertask.Servicio));
                    Usertask."Job No." := Rec."Nº Proyecto";
                    Usertask.Modify();
                    DoccAttach2.SetRange("Table ID", Database::"Cab Orden fijación");
                    DoccAttach2.SetRange("Line No.", Rec."Nº Orden");
                    If DoccAttach2.FindFirst() then
                        repeat
                            DoccAttach := DoccAttach2;
                            DoccAttach."Table ID" := Database::"User Task";
                            DoccAttach."No." := Format(Rec."Nº Orden");
                            DoccAttach."Document Type" := DoccAttach."Document Type"::Vallas;
                            DoccAttach."Line No." := 0;
                            If DoccAttach.Insert() Then;
                        until DoccAttach2.Next() = 0;
                    //Inserto los report
                    If Opcion = Opcion::Valla then begin
                        imprimir(Imagenes, IdDocPadre, 'Valla', Usertask, rDet);
                        Det.Reset();
                        Det.SetRange("Nº Orden", Rec."Nº Orden");
                        If Det.FindFirst() Then
                            repeat
                                DetTemp := Det;
                                DetTemp.Insert;
                            until Det.Next() = 0;
                        Det.DeleteAll();
                        if DetTemp.FindFirst() then
                            repeat
                                Det.DeleteAll();
                                Det := DetTemp;
                                Det.Insert;
                                Clear(TempBlob);
                                Clear(Outstr);
                                Clear(RecRef);
                                TempBlob.CreateOutStream(Outstr);
                                Cab.SetRange("Nº Orden", Rec."Nº Orden");
                                RecRef.GetTable(Cab);
                                Clear(Rep2);
                                Observaciones := Rec.GetWorkDescription();
                                Rep2.CargaObservaciones(Observaciones, Rec."Título");
                                Rep2.SetTableView(Cab);
                                Rep2.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                                //Report.SaveAs(Report::"Etiqueta orden fijacion Vallas", '', ReportFormat::Pdf, Outstr, RecRef);
                                RecRef.Close();
                                Clear(RecRef);
                                RecRef.GetTable(Usertask);
                                RecRef.Get(Usertask.RecordId);
                                TempBlob.CreateInStream(InStr);
                                DoccAttach.Init();
                                DoccAttach."Table ID" := Database::"User Task";
                                DoccAttach."No." := Format(Rec."Nº Orden");
                                DoccAttach."Document Type" := DoccAttach."Document Type"::Quote;
                                DoccAttach."Line No." := Det."Nº Reserva";
                                DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '-' + Format(DetTemp."Nº Reserva") + '.pdf');
                            Until DetTemp.Next() = 0;
                        Det.DeleteAll();
                        DetTemp.Reset();
                        if DetTemp.FindFirst() then
                            repeat
                                Det := DetTemp;
                                Det.Insert;
                            Until DetTemp.Next() = 0;
                        //DoccAttach.Insert();

                    end;
                    if Opcion = Opcion::Opi then begin
                        imprimir(Imagenes, IdDocPadre,
                        'Opi', Usertask, rDet);
                        Det.Reset();
                        Det.SetRange("Nº Orden", Rec."Nº Orden");
                        If Det.FindFirst() Then
                            repeat
                                DetTemp := Det;
                                DetTemp.Insert;
                            until Det.Next() = 0;
                        Det.DeleteAll();
                        if DetTemp.FindFirst() then
                            repeat
                                Det.DeleteAll();
                                Det := DetTemp;
                                Det.Insert;
                                Clear(TempBlob);
                                Clear(Outstr);
                                Clear(RecRef);
                                TempBlob.CreateOutStream(Outstr);
                                Clear(Rep);
                                Observaciones := Rec.GetWorkDescription();
                                Imagenes.SetRange("Nº Orden", Rec."Nº Orden");
                                Imagenes.SetRange("Es Qr", false);
                                Imagenes.SetRange("Valla Fijada", false);
                                RecRef.GetTable(Imagenes);
                                im.SetRange("Nº Orden", DetTemp."Nº Orden");
                                im.SetRange("Nº Imagen", DetTemp."Nº Imagen");
                                im.SetRange("Valla Fijada", False);
                                Rep.SetTableView(im);
                                Rep.Filtra(DetTemp."Nº Orden", DetTemp."Nº Imagen");
                                Rep.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                                //Report.SaveAs(Report::"Etiqueta orden fijacion Vallas", '', ReportFormat::Pdf, Outstr, RecRef);
                                RecRef.Close();
                                Clear(RecRef);
                                RecRef.GetTable(Usertask);
                                RecRef.Get(Usertask.RecordId);
                                TempBlob.CreateInStream(InStr);
                                DoccAttach.Init();
                                DoccAttach."Table ID" := Database::"User Task";
                                DoccAttach."Document Type" := DoccAttach."Document Type"::Quote;
                                DoccAttach."No." := Format(Rec."Nº Orden");
                                DoccAttach."Line No." := Det."Nº Reserva";
                                DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '-' + Format(DetTemp."Nº Reserva") + '.pdf');
                            Until DetTemp.Next() = 0;
                        Det.DeleteAll();
                        DetTemp.Reset();
                        if DetTemp.FindFirst() then
                            repeat
                                Det := DetTemp;
                                Det.Insert;
                            Until DetTemp.Next() = 0;
                        //DoccAttach.Insert();
                        //tm.Delete();

                    end;
                    if Opcion = Opcion::Otros then begin
                        imprimir(Imagenes, IdDocPadre, 'Otros', Usertask, rDet);
                        Det.Reset();
                        Det.SetRange("Nº Orden", Rec."Nº Orden");
                        //DoccAttach.Insert();
                        If Det.FindFirst() Then
                            repeat
                                DetTemp := Det;
                                DetTemp.Insert;
                            until Det.Next() = 0;
                        Det.DeleteAll();
                        if DetTemp.FindFirst() then
                            repeat
                                Det.DeleteAll();
                                Det := DetTemp;
                                Det.Insert;
                                Clear(TempBlob);
                                Clear(Outstr);
                                Clear(RecRef);
                                TempBlob.CreateOutStream(Outstr);
                                Cab.SetRange("Nº Orden", Rec."Nº Orden");
                                RecRef.GetTable(Cab);
                                Resource.ChangeCompany(CompanyName);
                                if rDet.Empresa <> '' then Resource.ChangeCompany(rDet.Empresa);
                                Resource.GET(rDet."Nº Recurso");
                                Clear(Rep2);
                                Observaciones := Rec.GetWorkDescription();
                                Rep2.CargaObservaciones(Observaciones, Resource.Medidas + ' ' + Rec."Título");
                                Rep2.SetTableView(Cab);
                                Rep2.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                                RecRef.Close();
                                Clear(RecRef);
                                RecRef.GetTable(Usertask);
                                RecRef.Get(Usertask.RecordId);
                                TempBlob.CreateInStream(InStr);
                                DoccAttach.Init();
                                DoccAttach."Table ID" := Database::"User Task";
                                DoccAttach."No." := Format(Rec."Nº Orden");
                                DoccAttach."Document Type" := DoccAttach."Document Type"::Quote;
                                DoccAttach."Line No." := Det."Nº Reserva";
                                DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '-' + Format(DetTemp."Nº Reserva") + '.pdf');
                            Until DetTemp.Next() = 0;
                        Det.DeleteAll();
                        DetTemp.Reset();
                        if DetTemp.FindFirst() then
                            repeat
                                Det := DetTemp;
                                Det.Insert;
                            Until DetTemp.Next() = 0;
                        //DoccAttach.Insert();

                    end;
                    Commit();
                    Page.RunModal(Page::"User Task Card", UserTask);
                    iF UserTask.EliminarTarea then begin
                        UserTask.Get(UserTask.ID);
                        Commit();
                        If Confirm('¿Desea borrar la tarea?') then begin
                            UserTask.Delete();
                            exit;
                        end;
                    end;

                    Commit();
                    UserTask.Get(UserTask.ID);
                    Id := UserTask.ID;
                    //If Opcion <> Opcion::Opi Then begin
                    DoccAttach.Reset();
                    rDet.Reset;
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Usertask."No.");
                    DoccAttach.SetRange("Document Type", 0);
                    DoccAttach.SetFilter("Line No.", '<>%1', 0);
                    If DoccAttach.Count = 0 Then DoccAttach.SetRange("No.", Format(Rec."Nº Orden"));
                    Message('Se generarán %1 tareas de fijación', DoccAttach.Count);
                    If DoccAttach.FindFirst() then
                        repeat

                            rDet.Reset();
                            rDet.SetRange("Nº Orden", Rec."Nº Orden");
                            rDet.SetRange("Nº Reserva", DoccAttach."Line No.");
                            rDet.FindFirst();
                            Resource.ChangeCompany(CompanyName);
                            Proyecto.ChangeCompany(CompanyName);
                            if rDet.Empresa <> '' then Resource.ChangeCompany(rDet.Empresa);
                            if rDet.Empresa <> '' then Proyecto.ChangeCompany(rDet.Empresa);
                            Proyecto.Get(rDet."Nº Proyecto");
                            Resource.Get(rDet."Nº Recurso");
                            UserTaskNew.FindLast();
                            Id := UserTaskNew.ID + 1;
                            UserTaskNew := Usertask;
                            UsertaskNew.Id := Id;
                            UsertaskNew."Parent ID" := UserTask.Id;
                            UserTaskNew.Insert();
                            UserTaskNew.Get(ID);
                            UserTaskNew.Title := Copystr('Fijación ' + Resource.Name + ' ' + Usertask.Title, 1, MaxStrLen(UserTaskNew.Title));
                            UserTaskNew.SetDescription('Fijación ' + Resource.Name + ' nº ' + Resource."No." + ' del proyecto ' + rDet."Nº proyecto" + ' del cliente ' + Proyecto."Bill-to Name" + ' ' + Proyecto."Nombre Comercial");
                            If Opcion = Opcion::Opi then begin
                                UserTaskNew.fastPhoto := true;
                                UserTaskNew.Resource := Resource."No.";
                            end;
                            if rDet.Empresa <> '' then
                                UserTaskNew.EmpresaTarea := rDet.Empresa
                            else
                                UserTaskNew.EmpresaTarea := CompanyName;
                            Usertasknew.Reserva := DoccAttach."Line No.";
                            UserTaskNew."Job No." := Proyecto."No.";
                            UserTaskNew."No." := Format(UsertaskNew.ID);
                            UserTaskNew.Estado := UserTask.Estado::Pendiente;
                            UserTaskNew.Modify();
                            Clear(Gtask);
                            DoccAttachTask := DoccAttach;
                            DoccAttachTask."No." := UsertaskNew."No.";
                            DoccAttachTask.Insert();
                            AdjuntarPlan(UserTaskNew);
                        //Generar Una vez Revisadas las tareas
                        //Gtask.CrearTareaFijacion(Rec, UsertaskNew);
                        until DoccAttach.Next() = 0;
                    Commit();
                    UserTaskNew.SetRange(OrdenFijacion, Rec."Nº Orden");
                    UserTaskNew.SetFilter(Reserva, '<>%1', 0);
                    Message('Se han generado %1 tareas de fijación', UserTaskNew.Count);
                    Page.RunModal(Page::"User Task List", UsertaskNew);
                    Commit();
                    If UserTaskNew.FindFirst() Then
                        repeat
                            Gtask.CrearTareaFijacion(Rec, UsertaskNew, Opcion, false);
                        until UserTaskNew.Next() = 0;


                    // end else begin
                    //     Clear(Gtask);
                    //     Gtask.CrearTareaFijacion(Rec, Usertask);
                    // end;
                    DoccAttach.Reset();
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Usertask."No.");
                    DoccAttach.SetRange("Document Type", 0);
                    DoccAttach.SetFilter("Line No.", '<>%1', 0);
                    //If Opcion <> Opcion::Opi then
                    DoccAttach.DeleteAll(true);
                    DoccAttach.Reset();
                    Procesos_Gtask.Email(UserTask, EmailResponsable, EmailSupervisor);
                    DoccAttach.Reset();
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetFilter("Document Type", '<>%1', 0);
                    DoccAttach.SetRange(Id, IdDocPadre);
                    if not DoccAttach.FindFirst() then begin
                        DoccAttachTemp.FindFirst();
                        repeat
                            DoccAttach := DoccAttachTemp;
                            If DoccAttach.Insert() then;
                        until DoccAttachTemp.Next() = 0;
                    end;
                    ficheros.SetRange("Table ID", Database::"User Task");
                    ficheros.SetFilter("Document Type", '>%1', 0);
                    ficheros.SetRange(Id, IdDocPadre);
                    If not ficheros.FindLast() then begin
                        // si no hay adjunto, vuelve a generar el pdf y, lo adjunta a la rtarea
                        ficheros := DoccAttachTemp;
                        If ficheros.insert() then;
                        Commit();
                    end;
                    EnviaCorreo(Usertask, true, '', false
                    , 'Tarea Fijación ' + Proyecto.Description,
                    EmailResponsable, EmailSupervisor, ListaCorreos,
                    'julian@malla.es;xcastell@malla.es;andreuserra@malla.es;lllompart@malla.es', User."Full Name", IdDocPadre);
                    //If Opcion <> 2 then 
                    Usertask.Delete();
                    UserTaskNew.Reset();
                    UserTaskNew.SetRange("Parent ID", UserTask.Id);
                    UserTaskNew.ModifyAll("Parent ID", 0, false);
                    Det.Reset();
                    Det.SetRange("Nº Orden", Rec."Nº Orden");
                    det.ModifyAll("Tiene Task", true);


                end;
            }
            action("Ver Tareas")
            {
                Image = "Task";
                ApplicationArea = All;
                Caption = 'Ver Tareas';
                trigger OnAction()
                var

                    Usertask: Record "User Task";

                begin
                    Usertask.SetRange(OrdenFijacion, Rec."Nº Orden");
                    If Not Usertask.FindFirst() then
                        Error('No existe una tarea para esta orden')
                    else
                        Page.RunModal(Page::"User Task List", Usertask);
                    iF UserTask.EliminarTarea then begin
                        Commit();
                        Usertask.Get(Usertask.ID);
                        UserTask.Delete(true);
                        exit;
                    end;
                    Commit()

                end;
            }
            action("Borrar Tarea")
            {
                Image = "Delete";
                ApplicationArea = All;
                Caption = 'Borrar Tarea';
                trigger OnAction()
                var
                    Gtask: Codeunit Gtask;
                    Usertask: Record "User Task";
                begin
                    Usertask.SetRange(OrdenFijacion, Rec."Nº Orden");
                    If Usertask.FindFirst() then begin
                        Gtask.DeleteTarea(Usertask.Id_Tarea);
                        Usertask.Delete();

                    end;
                end;
            }
            action(ReenviarCorreo)
            {
                Image = "Email";
                ApplicationArea = All;
                Caption = 'Reenviar Correo';
                trigger OnAction()
                var
                    Usertask: Record "User Task";
                    TareaCorreo: Record "User Task";
                    Procesos_GTask: Codeunit Procesos_GTask;
                    Proyecto: Record Job;
                    rDet: Record "Orden fijación";
                    EmailResponsable: Text;
                    EmailSupervisor: Text;
                    ListaCorreos: Text;
                    DepartamentoTarea: Text;
                    ServicioTarea: Text;
                    DescripcionCorreo: Text;
                    User: Record User;
                    DoccAttach: Record "Document Attachment";
                    IdDocPadre: Integer;
                begin
                    Usertask.SetRange(OrdenFijacion, Rec."Nº Orden");
                    if not Usertask.FindFirst() then
                        Error('No existe ninguna tarea para esta orden de fijación.');

                    User.Get(Usertask."Created By");

                    rDet.SetRange("Nº Orden", Rec."Nº Orden");
                    rDet.FindFirst();
                    Proyecto.ChangeCompany(CompanyName);
                    if rDet.Empresa <> '' then
                        Proyecto.ChangeCompany(rDet.Empresa);
                    if Usertask.EmpresaTarea <> '' then
                        Proyecto.ChangeCompany(Usertask.EmpresaTarea);
                    Proyecto.Get(Rec."Nº Proyecto");
                    if Proyecto."Nombre Comercial" = Proyecto."Bill-to Name" then
                        Proyecto."Nombre Comercial" := '';

                    DescripcionCorreo := 'Fijación soportes ' + Rec."Nº proyecto" + ' del cliente ' + Proyecto."Bill-to Name" + ' ' + Proyecto."Nombre Comercial";
                    TareaCorreo := Usertask;
                    TareaCorreo.SetDescription(DescripcionCorreo);

                    DoccAttach.Reset();
                    DoccAttach.SetRange("Table ID", Database::"User Task");
                    DoccAttach.SetRange("No.", Format(Rec."Nº Orden"));
                    DoccAttach.SetFilter("Document Type", '>%1', 0);
                    if DoccAttach.FindFirst() then
                        IdDocPadre := DoccAttach.Id;

                    DepartamentoTarea := 'TALLER';
                    ServicioTarea := 'TALLER';
                    Procesos_Gtask.DepartamentosPorCategoria(Usertask."User Task Group Assigned To", DepartamentoTarea, ServicioTarea);
                    Procesos_Gtask.DevuelveSupervisoryResponsable(
                        Usertask."Assigned To", Usertask.Supervisor, DepartamentoTarea, ServicioTarea,
                        Usertask."User Task Group Assigned To", EmailResponsable, EmailSupervisor, User, Usertask, ListaCorreos);
                    Procesos_Gtask.Email(TareaCorreo, EmailResponsable, EmailSupervisor);
                    EnviaCorreo(
                        TareaCorreo, true, '', false,
                        'Tarea Fijación ' + Proyecto.Description,
                        EmailResponsable, EmailSupervisor, ListaCorreos,
                        'julian@malla.es;xcastell@malla.es;andreuserra@malla.es;lllompart@malla.es',
                        User."Full Name", IdDocPadre);
                end;
            }
            action("Etiquetas QR Seleccionadas")
            {
                ApplicationArea = All;
                Caption = 'Etiquetas QR Seleccionadas';
                Image = TaskPage;
                trigger OnAction()
                var
                    rDet: Record "Orden fijación";
                    Etiquetas: Report "Etiqueta Qr Opis";
                    Resource: Record "Resource";
                    ResourceTemp: Record "Resource" temporary;
                begin
                    CurrPage."Lineas Orden Fijacion".Page.SetSelectionFilter(rDet);
                    if rDet.FindSet() then
                        repeat
                            If Not ResourceTemp.Get(rDet."Nº Recurso") then begin
                                Resource.Get(rDet."Nº Recurso");
                                ResourceTemp := Resource;
                                ResourceTemp.Insert();
                            end;

                        until rDet.Next() = 0;
                    Etiquetas.DesdeListadeRecursos(ResourceTemp);
                    Commit();
                    Etiquetas.RunModal();
                end;

            }

        }
        addbefore("Asignar Imagen Valla fijada a Lineas")
        {
            action("Recuperar Imagen Vallas fijadas")
            {
                ApplicationArea = All;
                Caption = 'Recuperar Imagen Vallas fijadas';
                Image = Picture;
                trigger OnAction()
                var
                    rImagenesOrdenFijacion: Record "Imagenes Orden fijación";
                    rDet: Record "Orden fijación";

                begin
                    If Confirm('¿Quiere seleccionar la imagen desde el proyecto?') Then begin
                        ExtraerImagenesJPG(Rec."Nº Orden");
                    end;
                    Message('Ahora deme asignar cada image a cada linea');
                end;

            }

        }
        addafter(AsignarImagenaLineas)
        {
            actionref(CreartareaRef; "Crear Tarea") { }
            actionref(VertareaRef; "Ver Tareas") { }
        }
    }
    trigger OnOpenPage()
    var

    begin
        CurrPage.Correos.Page.SetRelatedRecord(Database::"User Task", Rec.SystemId);
        CurrPage.Correos.Page.Load();
        CurrPage.Correos.Page.Update(false);
    end;

    trigger OnAfterGetCurrRecord()
    var
        DocumentAttach: Record "Document Attachment";
        DocumentAttach2: Record "Document Attachment";
        Id: Integer;
    begin
        CurrPage.Correos.Page.SetRelatedRecord(Database::"User Task", Rec.SystemId);
        CurrPage.Correos.Page.Load();
        CurrPage.Correos.Page.Update(false);
        DocumentAttach.SetRange("Table ID", Database::"Cab Orden fijación");
        DocumentAttach.DeleteAll(false);
        DocumentAttach2.SetRange("Table ID", Database::"Orden fijación");
        DocumentAttach2.SetRange(ID_Doc, Rec."Nº Orden");
        If DocumentAttach2.FindSet() Then
            repeat
                DocumentAttach := DocumentAttach2;
                DocumentAttach."Line No." := 0;
                DocumentAttach."Table ID" := Database::"Cab Orden fijación";
                id := DocumentAttach.ID;
                repeat
                    DocumentAttach.Id := Id;
                    Id += 1;
                Until DocumentAttach.Insert();
            until DocumentAttach2.Next() = 0;

    end;

    procedure EnviaCorreo(
       Var UserTask: Record "User Task";
       Adjunto: Boolean;
       Motivo: Text;
       Notificacion: Boolean;
       Asunto: Text;
       SendTo: Text;
       CC: Text;
       ListaCorreos: Text;
       BCC: Text; Nombre: Text;
       IdDocPadre: Integer)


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
        Intentos: Integer;
        PdfListo: Boolean;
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
            BigText := BigText + ('Se ha generado la Tarea: <b>' + UserTask.GetDescription() + ' </b> ');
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
        if CC <> '' then
            REmail."Send CC" := CC;
        if ListaCorreos <> '' then
            if REmail."Send To" = '' then
                REmail."Send To" := ListaCorreos
            else
                REmail."Send To" := REmail."Send To" + ';' + ListaCorreos;
        if BCC <> '' then
            REmail."Send BCC" := BCC;
        REmail.SetBodyText(BigText);
        REmail."From Name" := UserId;
        If Adjunto then begin

            // If Contratostemp.FindFirst() then
            //     repeat
            ficheros.SetRange("Table ID", Database::"User Task");
            ficheros.SetRange(Id, IdDocPadre);
            ficheros.SetFilter("Document Type", '>%1', 0);
            if not ficheros.FindFirst() then
                Error('No se ha encontrado el PDF de la orden %1. No se envía el correo.', UserTask.OrdenFijacion);
            repeat
                PdfListo := false;
                Intentos := 0;
                repeat
                    Intentos += 1;
                    Clear(Tempblob);
                    base64 := ficheros.ToBase64StringOcr(ficheros.url);
                    Clear(Cbase64);
                    if UrlToBase64(Tempblob, base64, AttachmentStream) then begin
                        //si filename ya con tiene la extensión no poner extension
                        if StrPos(ficheros."File Name", '.' + ficheros."File Extension") > 0 then
                            REmail.AddAttachment(AttachmentStream, ficheros."File Name")
                        else
                            REmail.AddAttachment(AttachmentStream, ficheros."File Name" + '.' + ficheros."File Extension");
                        PdfListo := true;
                    end else
                        if Intentos < 3 then
                            Sleep(2000);
                until PdfListo or (Intentos >= 3);
                if not PdfListo then
                    Error('No se ha podido obtener el PDF de la orden %1. No se envía el correo.', UserTask.OrdenFijacion);
            until ficheros.Next() = 0;
        end;
        REmail.AddSourceDocument(Database::"User Task", UserTask.SystemId);
        if REmail.Send(true, emilesc::Gtasks) then begin

        end;
    end;

    [TryFunction]
    procedure UrlToBase64(var TempBlob: Codeunit "Temp Blob"; var Base64: Text; Var InsTream: InStream)
    var
        OutStream: OutStream;
        Cbase64: Codeunit "Base64 Convert";
    begin
        Tempblob.CreateOutStream(OutStream);
        Cbase64.FromBase64(base64, OutStream);
        Tempblob.CreateInStream(InStream);


    end;

    procedure ExtraerImagenesJPG(NumeroOrden: Integer)
    var
        DocumentAttachment: Record "Document Attachment";
        ImagenesOrdenFijacion: Record "Imagenes Orden fijación";
        CabOrdenFijacion: Record "Cab Orden fijación";
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
        Base64Convert: Codeunit "Base64 Convert";
        Base64: Text;
        ContadorImagenes: Integer;
        Mensaje: Text;
        Linea: Integer;
    begin
        // Verificar que la orden de fijación existe
        if not CabOrdenFijacion.Get(NumeroOrden) then
            Error('La orden de fijación %1 no existe', NumeroOrden);

        // Buscar Document Attachments de tipo JPG
        DocumentAttachment.SetRange("Table ID", Database::Job);
        DocumentAttachment.SetRange("No.", CabOrdenFijacion."Nº Proyecto");
        DocumentAttachment.SetFilter("File Extension", 'jpg|jpeg|JPG|JPEG');
        ImagenesOrdenFijacion.SetRange("Nº Orden", NumeroOrden);
        ImagenesOrdenFijacion.SetRange("Valla Fijada", true);
        If ImagenesOrdenFijacion.FindLast() then Linea := ImagenesOrdenFijacion."Nº Imagen";
        if DocumentAttachment.FindSet() then begin
            repeat
                // Obtener el contenido del archivo
                //DocumentAttachment.CalcFields("Document Reference ID");
                if DocumentAttachment.Url <> '' then begin
                    // Crear nuevo registro en Imagenes Orden fijación
                    ImagenesOrdenFijacion.Init();
                    ImagenesOrdenFijacion."Nº Orden" := NumeroOrden;
                    Linea += 10000;
                    ImagenesOrdenFijacion."Nº Imagen" := Linea;
                    ImagenesOrdenFijacion."Valla Fijada" := true;
                    ImagenesOrdenFijacion."Nombre" := CopyStr(DocumentAttachment."File Name", 1, 250);
                    ImagenesOrdenFijacion."Extension" := DocumentAttachment."File Extension";
                    ImagenesOrdenFijacion."Tipo" := ImagenesOrdenFijacion."Tipo"::Image;
                    ImagenesOrdenFijacion.Url := DocumentAttachment.Url;
                    // Generar URL desde Base64
                    ImagenesOrdenFijacion.Id := ImagenesOrdenFijacion."Nº Imagen";

                    if ImagenesOrdenFijacion.Insert(true) then
                        ContadorImagenes += 1;
                end;
            until DocumentAttachment.Next() = 0;

            Mensaje := StrSubstNo('Se han extraído %1 imágenes JPG de los Document Attachments y guardado en Imagenes Orden fijación', ContadorImagenes);
            Message(Mensaje);
        end else begin
            Message('No se encontraron Document Attachments de tipo JPG para la orden %1', NumeroOrden);
        end;
    end;


    /// <summary>
    /// Siguiente Nº línea libre para adjuntos tipo Vallas en la tarea (evita duplicar clave con Line No.=0).
    /// </summary>
    local procedure ProximaLineaDocumentoAdjuntoVallasUserTask(TaskNo: Code[20]): Integer
    var
        DA: Record "Document Attachment";
    begin
        DA.Reset();
        DA.SetRange("Table ID", Database::"User Task");
        DA.SetRange("No.", TaskNo);
        DA.SetRange("Document Type", DA."Document Type"::Vallas);
        if DA.FindLast() then
            exit(DA."Line No." + 1);
        exit(0);
    end;

    procedure Imprimir(Var Imagenes: Record "Imagenes Orden fijación";
    var IdDocPadre: Integer; Opcion: text; var Usertask: Record "User Task"; var rDet: Record "Orden fijación")
    var
        DoccAttach: Record "Document Attachment";
        TM: Record "Tenant Media";
        im: Record "Imagenes Orden fijación";
        Rep: Report "Etiqueta orden fijacion Opis";
        Outstr: OutStream;
        RecRef: RecordRef;
        InStr: InStream;
        DoccAttach3: Record "Document Attachment";
        Cab: Record "Cab Orden fijación";
        Proyecto: Record "Job";
        Rep2: Report "Etiqueta fijacion soportes";
        Observaciones: Text;
        Resource: Record "Resource";
    begin
        if Opcion = 'Valla' then begin
            DoccAttach.Init();
            DoccAttach."Table ID" := Database::"User Task";
            DoccAttach."No." := Format(Rec."Nº Orden");
            DoccAttach."Document Type" := DoccAttach."Document Type"::Vallas;

            TM.Init();
            TM.ID := CreateGuid();
            TM.Description := StrSubstNo('Signature %1', format(CurrentDateTime));
            TM."Mime Type" := 'Pdf/pdf';
            TM."Company Name" := COMPANYNAME;
            TM."File Name" := TM.Description + '.pdf';
            TM.Height := 250;
            TM.Width := 250;
            TM.CalcFields(Content);
            TM.Content.CreateOutStream(Outstr);
            Cab.SetRange("Nº Orden", Rec."Nº Orden");
            RecRef.GetTable(Cab);
            Report.SaveAs(Report::"Etiqueta orden fijacion Vallas", '', ReportFormat::Pdf, Outstr, RecRef);
            RecRef.Close();
            Clear(RecRef);
            RecRef.GetTable(Usertask);
            RecRef.Get(Usertask.RecordId);
            TM.Insert();
            tm.CalcFields(Content);
            Tm.Content.CreateInStream(InStr);
            DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '.pdf');
            IdDocPadre := DoccAttach.Id;
            DoccAttachTemp := DoccAttach;
            If DoccAttachTemp.insert() then;
            tm.Delete();
        end;
        if Opcion = 'Opi' then begin
            DoccAttach.Init();
            DoccAttach."Table ID" := Database::"User Task";
            DoccAttach."No." := Format(Rec."Nº Orden");
            DoccAttach."Line No." := 0;
            Imagenes.SetRange("Nº Orden", Rec."Nº Orden");
            Imagenes.SetRange("Es Qr", false);
            Imagenes.SetRange("Valla Fijada", false);
            if not Imagenes.FindSet() then
                if not Confirm('No se encontraron imágenes para la orden de fijación %1, no se adjuntará pdf a la tarea, ¿desea continuar?', false, Rec."Nº Orden") then
                    error('Proceso cancelado');
            If Imagenes.FindSet() then
                repeat
                    im.SetRange("Nº Orden", Imagenes."Nº Orden");
                    im.SetRange("Nº Imagen", Imagenes."Nº Imagen");
                    im.SetRange("Es Qr", false);
                    im.SetRange("Valla Fijada", false);
                    if not im.FindFirst() then
                        if not Confirm('No se encontraron imágenes para la orden de fijación %1, no se adjuntará pdf a la tarea, ¿desea continuar?', false, Rec."Nº Orden") then
                            error('Proceso cancelado');
                    clear(rep);
                    Rep.Filtra(Imagenes."Nº Orden", Imagenes."Nº Imagen");
                    rep.SetTableView(im);
                    DoccAttach.Init();
                    DoccAttach."Table ID" := Database::"User Task";
                    DoccAttach."No." := Format(Rec."Nº Orden");
                    DoccAttach."Document Type" := DoccAttach."Document Type"::Opis;
                    DoccAttach."Line No." := Imagenes."Nº Imagen";

                    Clear(TM);

                    TM.Init();
                    TM.ID := CreateGuid();
                    TM.Description := StrSubstNo('Signature %1', format(CurrentDateTime));
                    TM."Mime Type" := 'Pdf/pdf';
                    TM."Company Name" := COMPANYNAME;
                    TM."File Name" := TM.Description + '.pdf';
                    TM.Height := 250;
                    TM.Width := 250;
                    TM.CalcFields(Content);
                    TM.Content.CreateOutStream(Outstr);
                    Clear(RecRef);
                    RecRef.GetTable(Imagenes);
                    Rep.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
                    TM.Insert();
                    tm.CalcFields(Content);
                    Tm.Content.CreateInStream(InStr);
                    Clear(RecRef);
                    RecRef.GetTable(Usertask);
                    RecRef.Get(Usertask.RecordId);
                    If DoccAttach3.Get(Database::"User Task", Format(Usertask.Id), DoccAttach."Document Type"::Opis, Imagenes."Nº Imagen", DoccAttach.Id) then
                        DoccAttach3.Delete();
                    DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '.pdf');
                    IdDocPadre := DoccAttach.Id;
                    DoccAttachTemp := DoccAttach;
                    If DoccAttachTemp.insert() then;
                    RecRef.Close();
                    tm.Delete();
                until Imagenes.NEXT = 0;
        end;
        if Opcion = 'Otros' then begin
            DoccAttach.Init();
            DoccAttach."Table ID" := Database::"User Task";
            DoccAttach."No." := Format(Rec."Nº Orden");
            DoccAttach."Document Type" := DoccAttach."Document Type"::Order;
            DoccAttach."Line No." := 0;
            Clear(TM);
            TM.Init();
            TM.ID := CreateGuid();
            TM.Description := StrSubstNo('Signature %1', format(CurrentDateTime));
            TM."Mime Type" := 'Pdf/pdf';
            TM."Company Name" := COMPANYNAME;
            TM."File Name" := TM.Description + '.pdf';
            TM.Height := 250;
            TM.Width := 250;
            TM.CalcFields(Content);
            TM.Content.CreateOutStream(Outstr);
            Clear(RecRef);
            Cab.SetRange("Nº Orden", Rec."Nº Orden");
            RecRef.GetTable(Cab);
            Proyecto.ChangeCompany(CompanyName);
            if rDet.Empresa <> '' then Proyecto.ChangeCompany(rDet.Empresa);
            Proyecto.GET(rDet."Nº Proyecto");
            rDet.SETRANGE("Nº Orden", Rec."Nº Orden");
            rDet.FindFirst();
            Resource.ChangeCompany(CompanyName);
            if rDet.Empresa <> '' then Resource.ChangeCompany(rDet.Empresa);
            Resource.GET(rDet."Nº Recurso");
            Observaciones := Rec.GetWorkDescription();
            Rep2.CargaObservaciones(Observaciones, Resource.Medidas + ' ' + Rec."Título");
            Rep2.SetTableView(Cab);
            Rep2.SaveAs('', ReportFormat::Pdf, Outstr, RecRef);
            TM.Insert();
            tm.CalcFields(Content);
            Tm.Content.CreateInStream(InStr);
            Clear(RecRef);
            RecRef.GetTable(Usertask);
            RecRef.Get(Usertask.RecordId);
            DoccAttach.SaveAttachmentFromStream(InStr, RecRef, Format(Rec."Nº Orden") + '.pdf');
            IdDocPadre := DoccAttach.Id;
            DoccAttachTemp := DoccAttach;
            If DoccAttachTemp.insert() then;
            RecRef.Close();
            tm.Delete();
        end;
        AdjuntarPlan(Usertask);
    end;

    local procedure AdjuntarPlan(var Tarea: Record "User Task")
    var
        Linea: Record "Orden fijación";
        Cab: Record "Cab Orden fijación";
        Adjunto: Record "Document Attachment";
        Plan: Report "Plan trabajo fijación";
        TempBlob: Codeunit "Temp Blob";
        RecRef: RecordRef;
        OutStr: OutStream;
        InStr: InStream;
    begin
        if not Linea.HayEnlaces(Rec."Nº Orden") then
            exit;
        Adjunto.SetRange("Table ID", Database::"User Task");
        Adjunto.SetRange("No.", Tarea."No.");
        Adjunto.SetFilter("File Name", 'Plan de trabajo %1*', Format(Rec."Nº Orden"));
        if not Adjunto.IsEmpty() then
            exit;

        Cab.SetRange("Nº Orden", Rec."Nº Orden");
        TempBlob.CreateOutStream(OutStr);
        RecRef.GetTable(Cab);
        Plan.SaveAs('', ReportFormat::Pdf, OutStr, RecRef);
        RecRef.Close();
        Clear(RecRef);
        RecRef.GetTable(Tarea);
        RecRef.Get(Tarea.RecordId);
        TempBlob.CreateInStream(InStr);
        Adjunto.Init();
        Adjunto."Table ID" := Database::"User Task";
        Adjunto."No." := Tarea."No.";
        Adjunto."Line No." := 0;
        Adjunto.SaveAttachmentFromStream(InStr, RecRef, 'Plan de trabajo ' + Format(Rec."Nº Orden") + '.pdf');
        RecRef.Close();
    end;

    var
        DoccAttachTemp: Record "Document Attachment" temporary;
}
pageextension 93162 "Imagenes Orden fijacion ext" extends "Imagenes Orden fijacion"
{
    layout
    {
        addafter(Nombre)
        {
            field(Url; Rec.Url)
            {
                Caption = 'Url';
                ApplicationArea = All;
                trigger OnDrillDown()
                begin
                    Hyperlink(Rec.Url);
                end;

                trigger OnAssistEdit()
                begin
                    Hyperlink(Rec.Url);
                end;
            }
        }
    }
}