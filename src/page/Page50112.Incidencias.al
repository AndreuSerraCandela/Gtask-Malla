page 50112 "Incidencias Taller"
{
    PageType = Card;
    SourceTable = "Incidencias";
    //ApplicationArea = All;
    //UsageCategory = Documents;
    layout
    {
        area(content)
        {
            group(DescripciónAmpliada)
            {
                ShowCaption = false;

                field("Descripción Ampliada"; Description)
                {
                    MultiLine = true;
                    Caption = 'Descripción Ampliada';

                    ExtendedDatatype = RichContent;
                    ApplicationArea = All;
                    trigger OnValidate()
                    begin
                        Rec.SetWorkDescription(description);
                    end;
                }
            }
            group(General)
            {

                field("No."; Rec."No.") { ApplicationArea = All; }
                field(Description; Rec."Descripción")
                {
                    ApplicationArea = All;
                    Caption = 'Descripción';
                    ToolTip = 'Descripción de la incidencia';

                }
                field("Tipo Elemento"; Rec."Tipo Elemento") { ApplicationArea = All; }
                field("Recurso/Parada"; Rec.Recurso) { ApplicationArea = All; }
                field("Tipo Incidencia"; Rec."Tipo Incidencia") { ApplicationArea = All; }
                field("SubTipo Incidencia"; Rec."SubTipo Incidencia") { ApplicationArea = All; }
                field("Tipo Intervención"; Rec."Tipo Intervención") { ApplicationArea = All; }
                field("Fecha Hora"; Rec."FechaHora") { ApplicationArea = All; }
                field("Estado"; Rec."Estado") { ApplicationArea = All; }
                //comunicado por EMT
                field("Comunicado por EMT"; Rec."Comunicado por EMT") { ApplicationArea = All; }
                field("Id Mensaje WA"; Rec."Id Mensaje WA")
                {
                    ApplicationArea = All;
                    ToolTip = 'Identificador del último mensaje de WhatsApp registrado para esta incidencia.';
                    Editable = false;
                }
                //fecha de actuacion
                field("Fecha Actuacion"; Rec."Fecha Actuacion") { ApplicationArea = All; }
                //frecuencia
                field("Frecuencia"; Rec."Frecuencia") { ApplicationArea = All; }
                //es peticion
                field("Es Peticion"; Rec."Es Peticion") { ApplicationArea = All; }
                field("Usuario"; NombreUsuario)
                {
                    Caption = 'Usuario';
                    ApplicationArea = All;
                    ToolTip = 'ID del usuario que creó la incidencia';
                    trigger OnLookup(var Text: Text): Boolean
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        If Page.RunModal(Page::UsuariosGtask, Usuario) = Action::LookupOK then begin
                            NombreUsuario := Usuario.Nombre + ' ' + Usuario.Apellido;
                            exit(true);
                        end;
                    end;

                    trigger OnValidate()
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        Usuario.SetRange(Nombre, NombreUsuario);
                        If Usuario.FindFirst() then begin
                            Rec.Usuario := Usuario."Id Usuario";
                            Rec.Modify();
                        end;
                    end;
                }
                field("Usuario Seguimiento"; NombreUsuarioSeguimiento)
                {
                    Caption = 'Usuario seguimiento';
                    ApplicationArea = All;
                    ToolTip = 'Usuario que hace el seguimiento de la incidencia.';
                    trigger OnLookup(var Text: Text): Boolean
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        if Page.RunModal(Page::UsuariosGtask, Usuario) = Action::LookupOK then begin
                            NombreUsuarioSeguimiento := Usuario.Nombre + ' ' + Usuario.Apellido;
                            Rec."Usuario Seguimiento" := Usuario."Id Usuario";
                            exit(true);
                        end;
                    end;

                    trigger OnValidate()
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        Usuario.SetRange(Nombre, NombreUsuarioSeguimiento);
                        if Usuario.FindFirst() then begin
                            Rec."Usuario Seguimiento" := Usuario."Id Usuario";
                            NombreUsuarioSeguimiento := Usuario.Nombre + ' ' + Usuario.Apellido;
                        end;
                    end;
                }

            }
            part(ImagenesAsociadas; "Imagenes Orden fijacion")
            {
                Caption = 'Imagenes Asociadas';
                ApplicationArea = All;
                SubPageLink = "Nº Orden" = field("Nº Orden"), "Es Incidencia" = const(true);
                SubPageView = where("Es Incidencia" = const(true), "Nº Orden" = filter(<> 0));
                Visible = true;
            }
            part(ImagenesNoAsociadas; "Imagenes Orden fijacion")
            {
                Caption = 'Imagenes No Asociadas';
                ApplicationArea = All;
                SubPageLink = "Nº Orden" = const(0), "Es Incidencia" = const(true);
                SubPageView = where("Es Incidencia" = const(true));
                Visible = true;
            }
        }
        area(factboxes)
        {
            part("Asociadas"; "Ocr Viewer Part")
            {
                ApplicationArea = All;
                Provider = ImagenesAsociadas;
                SubPageLink = "Nº Orden" = field("Nº Orden"), "Nº Imagen" = field("Nº Imagen");

            }
            part("No Asociadas"; "Ocr Viewer Part")
            {
                ApplicationArea = All;
                Provider = ImagenesNoAsociadas;
                SubPageLink = "Nº Orden" = field("Nº Orden"), "Nº Imagen" = field("Nº Imagen");
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action("Restaurar Incidencia")
            {
                ApplicationArea = All;
                Caption = 'Restaurar Incidencia';
                Image = Restore;
                trigger OnAction()
                var
                    rDet: Record "Incidencias";
                    OrdenFijacion: Record "Cab Orden fijación";
                begin
                    //Crea Orden fijación si no existe
                    If not OrdenFijacion.Get(Rec."Nº Orden") then begin
                        OrdenFijacion.Init();
                        OrdenFijacion."Nº Orden" := Rec."Nº Orden";
                        OrdenFijacion.Insert();
                    end;
                end;
            }
            action("Asignar Imagen a la Incidencia")
            {
                ApplicationArea = All;
                Caption = 'Asignar Imagen a la Incidencia';
                Image = Picture;
                trigger OnAction()
                var
                    rImagenesOrdenFijacion: Record "Imagenes Orden fijación";
                    rImagenesOrdenFijaciontemp: Record "Imagenes Orden fijación" temporary;
                    rDet: Record "Incidencias";

                begin
                    rDet.Get(Rec."No.");
                    CurrPage.ImagenesNoAsociadas.Page.SetSelectionFilter(rImagenesOrdenFijacion);
                    if rImagenesOrdenFijacion.FindSet() then
                        repeat
                            rImagenesOrdenFijaciontemp := rImagenesOrdenFijacion;
                            rImagenesOrdenFijaciontemp.Insert();
                            rImagenesOrdenFijacion.Delete();
                        until rImagenesOrdenFijacion.Next() = 0;
                    if rImagenesOrdenFijaciontemp.FindSet() then
                        repeat
                            rImagenesOrdenFijacion := rImagenesOrdenFijaciontemp;
                            rDet.TestField("Nº Orden");
                            rImagenesOrdenFijacion."Nº Orden" := rDet."Nº Orden";
                            rImagenesOrdenFijacion.Insert();
                        until rImagenesOrdenFijaciontemp.Next() = 0;
                end;

            }
            action("Desasignar Imagen de la Incidencia")
            {
                ApplicationArea = All;
                Caption = 'Desasignar Imagen de la Incidencia';
                Image = Delete;
                trigger OnAction()
                var
                    rImagenesOrdenFijacion: Record "Imagenes Orden fijación";
                    rDet: Record "Incidencias";

                begin
                    rDet.Get(Rec."No.");
                    CurrPage.ImagenesAsociadas.Page.GetRecord(rImagenesOrdenFijacion);
                    rImagenesOrdenFijacion.ModifyAll("Nº Orden", 0);
                end;

            }
            action(CrearOrdenTrabajo)
            {
                ApplicationArea = All;
                Caption = 'Crear orden de trabajo';
                Image = NewDocument;
                ToolTip = 'Crea la orden de trabajo de esta incidencia. Si ya tiene tarea, la enlaza con esa y no crea otra.';
                trigger OnAction()
                var
                    Incidencia: Record Incidencias;
                    Gtask: Codeunit Gtask;
                begin
                    Incidencia.Get(Rec."No.");
                    Gtask.CrearOrdenTrabajoIncidencia(Incidencia);
                    CurrPage.Update(false);
                    Page.Run(Page::"Ordenes Trabajo", Incidencia);
                end;
            }
            action("Crear Incidencia")
            {
                ApplicationArea = All;
                Caption = 'Crear Incidencia Gtask';
                Image = Create;
                trigger OnAction()
                var
                    rDet: Record "Incidencias";
                    Gtask: Codeunit "Gtask";
                begin
                    rDet.Get(Rec."No.");
                    Gtask.CreateIncidencia(rDet);
                end;

            }
            action(MensajesWhatsApp)
            {
                ApplicationArea = All;
                Caption = 'Mensajes WhatsApp';
                Image = SendTo;
                ToolTip = 'Abre los mensajes de WhatsApp vinculados a esta incidencia (mismo origen de registro).';
                trigger OnAction()
                var
                    Procesos_GTask: Codeunit Procesos_GTask;
                begin
                    Procesos_GTask.AbrirListaMensajesWhatsAppIncidencia(Rec);
                end;
            }
            action("Procesar Imagen con LM Studio")
            {
                ApplicationArea = All;
                Caption = 'Procesar Imagen con LM Studio';
                Image = Picture;
                ToolTip = 'Analiza la imagen seleccionada con LM Studio para extraer número de parada y descripción de la incidencia';

                trigger OnAction()
                var
                    rImagenesOrdenFijacion: Record "Imagenes Orden fijación";
                    Gtask: Codeunit GTask;
                    Procesos_GTask: Codeunit Procesos_GTask;
                    ImageBase64: Text;
                    ResponseJson: Text;
                    JsonResponse: JsonObject;
                    JsonCampo: JsonToken;
                    StopNumber: Text;
                    Description: Text;
                    Resource: Record Resource;
                    ParaDasBus: Record "Emplazamientos";
                    ResourceCode: Code[20];
                    Success: Boolean;
                    ErrorMessage: Text;
                    Control: Codeunit "Controlprocesos";
                    Stop: Boolean;
                begin
                    // Intentar obtener la imagen de las asociadas primero
                    Clear(rImagenesOrdenFijacion);
                    CurrPage.ImagenesAsociadas.Page.GetRecord(rImagenesOrdenFijacion);
                    if rImagenesOrdenFijacion."Nº Imagen" = 0 then begin
                        // Si no hay en asociadas, intentar en no asociadas
                        Clear(rImagenesOrdenFijacion);
                        CurrPage.ImagenesNoAsociadas.Page.GetRecord(rImagenesOrdenFijacion);
                        if rImagenesOrdenFijacion."Nº Imagen" = 0 then begin
                            Message('Por favor, seleccione una imagen para procesar.');
                            exit;
                        end;
                    end;

                    // Verificar que la imagen tiene URL
                    if rImagenesOrdenFijacion.Url = '' then begin
                        Message('La imagen seleccionada no tiene URL.');
                        exit;
                    end;

                    // Convertir la imagen a base64
#If CLEAN27
                    ImageBase64 := Control.ToBase64StringOcr(rImagenesOrdenFijacion.Url);
#else
                    ImageBase64 := rImagenesOrdenFijacion.ToBase64StringOcr(rImagenesOrdenFijacion.Url);
#endif

                    if ImageBase64 = '' then begin
                        Message('No se pudo convertir la imagen a base64.');
                        exit;
                    end;

                    // Llamar a la función de LM Studio
                    ResponseJson := Procesos_GTask.ProcessImageWithLMStudio(ImageBase64);

                    // Procesar la respuesta
                    Clear(JsonResponse);
                    if not JsonResponse.ReadFrom(ResponseJson) then begin
                        Message('Error al procesar la respuesta de LM Studio.');
                        exit;
                    end;

                    // Verificar si fue exitoso
                    if JsonResponse.Get('success', JsonCampo) then
                        Success := JsonCampo.AsValue().AsBoolean()
                    else
                        Success := false;

                    if not Success then begin
                        if JsonResponse.Get('error', JsonCampo) then
                            ErrorMessage := JsonCampo.AsValue().AsText()
                        else
                            ErrorMessage := 'Error desconocido al procesar la imagen.';
                        Message('Error: %1', ErrorMessage);
                        exit;
                    end;

                    // Extraer número de parada
                    if JsonResponse.Get('stop_number', JsonCampo) then begin
                        StopNumber := JsonCampo.AsValue().AsText();
                        if (StopNumber <> '') and (StopNumber <> 'null') then begin
                            // Buscar el recurso por el número de parada
                            // El formato puede ser P123 o PARADA_P123
                            ResourceCode := StopNumber;
                            if CopyStr(ResourceCode, 1, 7) = 'PARADA_' then begin
                                ResourceCode := CopyStr(ResourceCode, 8);
                                Stop := True;
                            end;
                            if CopyStr(ResourceCode, 1, 1) = 'P' then begin
                                ResourceCode := CopyStr(ResourceCode, 2);
                                Stop := True;
                            end;


                            // Buscar el recurso
                            If Stop then begin
                                If ParaDasBus.Get(ParaDasBus."Tipo Emplazamiento"::Opis, ResourceCode) then begin
                                    Rec.Recurso := ParaDasBus."Nº Emplazamiento";
                                    Rec."Tipo Elemento" := Rec."Tipo Elemento"::Parada;
                                    Rec.Modify();
                                end else begin
                                    Message('Número de parada encontrado: %1, pero no se encontró la parada correspondiente.', StopNumber);
                                end;
                            end else begin
                                if Resource.Get(ResourceCode) then begin
                                    Rec.Recurso := ResourceCode;
                                    Rec."Tipo Elemento" := Rec."Tipo Elemento"::Recurso;
                                    Rec.Modify();
                                end else begin
                                    // Intentar buscar como parada
                                    If ParaDasBus.Get(ParaDasBus."Tipo Emplazamiento"::Opis, ResourceCode) then begin
                                        Rec.Recurso := ParaDasBus."Nº Emplazamiento";
                                        Rec."Tipo Elemento" := Rec."Tipo Elemento"::Parada;
                                        Rec.Modify();
                                    end else begin
                                        Message('Número de parada, ni como recurso ni como parada encontrado: %1,', StopNumber);
                                    end;
                                end;
                            end;
                        end;
                    end;

                    // Extraer descripción
                    if JsonResponse.Get('description', JsonCampo) then begin
                        Description := JsonCampo.AsValue().AsText();
                        if (Description <> '') and (Description <> 'null') and (Description <> 'Sin incidencia visible') then begin
                            if StrLen(Description) > MaxStrLen(Rec."Descripción") then
                                Description := CopyStr(Description, 1, MaxStrLen(Rec."Descripción"));
                            Rec."Descripción" := Description;
                            Rec.Modify();
                        end;
                    end;

                    Message('Imagen procesada correctamente.\Número de parada: %1\Descripción: %2', StopNumber, Description);
                end;
            }


        }

        area(Promoted)
        {
            actionref(AsignarImagenaLineas; "Asignar Imagen a la Incidencia")

            {

            }
            actionref(DesasignarImagenaLineas; "Desasignar Imagen de la Incidencia")
            {

            }
            actionref(CrearOrdenTrabajoPromoted; CrearOrdenTrabajo) { }
            actionref(CrearIncidencia; "Crear Incidencia") { }
            actionref(MensajesWhatsAppPromoted; MensajesWhatsApp) { }
        }
    }
    trigger OnOpenPage()
    begin
        CurrPage.ImagenesNoAsociadas.Page.MarcaIncidencia();

    end;

    trigger OnAfterGetRecord()
    var
        Usuario: Record UsuariosGtask;
    begin
        Description := Rec.GetWorkDescription();
        If not IsNullGuid(Rec.Usuario) then begin
            Usuario.SetRange("Id Usuario", Rec.Usuario);
            If Usuario.FindFirst() then begin
                NombreUsuario := Usuario.Nombre + ' ' + Usuario.Apellido;
            end;
        end;
        NombreUsuarioSeguimiento := '';
        if not IsNullGuid(Rec."Usuario Seguimiento") then begin
            Usuario.SetRange("Id Usuario", Rec."Usuario Seguimiento");
            if Usuario.FindFirst() then
                NombreUsuarioSeguimiento := Usuario.Nombre + ' ' + Usuario.Apellido;
        end;

    end;

    var
        Description: Text;
        NombreUsuario: Text;
        NombreUsuarioSeguimiento: Text;

}
page 50117 "Lista Incidencias Taller"
{
    PageType = List;
    SourceTable = "Incidencias";
    CardPageId = "Incidencias Taller";
    ApplicationArea = All;
    UsageCategory = Documents;
    SourceTableView = where("Tipo Intervención" = const(Correctivo));
    layout
    {
        area(content)
        {
            repeater(Detalle)
            {
                field("No."; Rec."No.")
                {
                    ApplicationArea = All;
                    trigger OnDrillDown()
                    var
                        Gtask: Codeunit Gtask;
                    begin
                        if IsPeticion then begin
                            Gtask.AsegurarParteMantenimiento(Rec);
                            Commit();
                            Page.RunModal(Page::"Ordenes Trabajo", Rec);
                        end else
                            Page.RunModal(Page::"Incidencias Taller", Rec);
                    end;
                }

                field("Descripción"; Rec."Descripción") { ApplicationArea = All; }
                field("Dosier Origen"; Rec."Dosier Origen")
                {
                    ApplicationArea = All;
                    ToolTip = 'Dosier preventivo del que proviene esta incidencia correctiva.';
                }
                field(Recurso; Rec.Recurso) { ApplicationArea = All; }
                field("Nombre Recurso"; Rec.NombreElemento()) { ApplicationArea = All; }
                //direccion
                field("Dirección"; Rec.Dirección) { ApplicationArea = All; }
                field("PuntoX"; Rec.PuntoX) { ApplicationArea = All; }
                field("PuntoY"; Rec.PuntoY) { ApplicationArea = All; }
                field("Tipo Incidencia"; Rec."Tipo Incidencia") { ApplicationArea = All; }
                field("SubTipo Incidencia"; Rec."SubTipo Incidencia") { ApplicationArea = All; }
                field("Fecha Hora"; Rec."FechaHora") { ApplicationArea = All; }
                field("Estado"; Rec."Estado")
                {
                    ApplicationArea = All;
                    Caption = 'Estado incidencia';
                    ToolTip = 'Estado de la incidencia (Abierta, En progreso, Cerrada, etc.).';
                }
                field("Estado Tarea"; EstadoTareaTxt)
                {
                    ApplicationArea = All;
                    Caption = 'Estado tarea';
                    ToolTip = 'Estado de la tarea GTask/BC vinculada a esta incidencia (Pendiente, En proceso, Finalizado, Cancelado).';
                    Editable = false;
                }
                field("URL Primera Imagen"; UrlPrimeraImagen)
                {
                    Caption = 'URL Primera Imagen';
                    ApplicationArea = All;
                    ToolTip = 'URL de la primera imagen asociada a esta incidencia';
                    Editable = false;
                }
                field("Usuario"; NombreUsuario)
                {
                    Caption = 'Usuario';
                    ApplicationArea = All;
                    ToolTip = 'ID del usuario que creó la incidencia';
                    trigger OnLookup(var Text: Text): Boolean
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        If Page.RunModal(Page::UsuariosGtask, Usuario) = Action::LookupOK then begin
                            NombreUsuario := Usuario.Nombre + ' ' + Usuario.Apellido;
                            Rec.Usuario := Usuario."Id Usuario";
                            Rec.Modify();
                            exit(true);
                        end;
                    end;

                    trigger OnValidate()
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        Usuario.SetRange(Nombre, NombreUsuario);
                        If Usuario.FindFirst() then begin
                            NombreUsuario := Usuario.Nombre + ' ' + Usuario.Apellido;
                            Rec.Usuario := Usuario."Id Usuario";
                            if IsNullGuid(Rec."Usuario Seguimiento") then
                                Rec."Usuario Seguimiento" := Usuario."Id Usuario";
                            Rec.Modify();
                        end;
                    end;
                }
                field(Id_Uduario_Gtask; Rec.ID_UsuarioGtask(Rec.Usuario))
                {
                    Caption = 'ID Usuario Gtask';
                    ApplicationArea = All;
                    ToolTip = 'ID del usuario que creó la incidencia';
                    Editable = false;
                    Enabled = false;
                }
                field("Usuario Asignado"; NombreUsuarioAsignado)
                {
                    Caption = 'Usuario Asignado';
                    ApplicationArea = All;
                    ToolTip = 'ID del usuario que asignó la incidencia';
                    trigger OnLookup(var Text: Text): Boolean
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        If Page.RunModal(Page::UsuariosGtask, Usuario) = Action::LookupOK then begin
                            NombreUsuarioAsignado := Usuario.Nombre + ' ' + Usuario.Apellido;
                            Rec."Usuario Asignado" := Usuario."Id Usuario";
                            Rec.Modify();
                            exit(true);
                        end;
                    end;

                    trigger OnValidate()
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        Usuario.SetRange(Nombre, NombreUsuario);
                        If Usuario.FindFirst() then begin
                            NombreUsuarioAsignado := Usuario.Nombre + ' ' + Usuario.Apellido;
                            Rec."Usuario Asignado" := Usuario."Id Usuario";
                            Rec.Modify();
                        end;
                    end;
                }
                field(Id_Uduario_Gtask_Asignado; Rec.ID_UsuarioGtask(Rec."Usuario Asignado"))
                {
                    Caption = 'ID Usuario Gtask Asignado';
                    ApplicationArea = All;
                    ToolTip = 'ID del usuario que asignó la incidencia';
                    Editable = false;
                    Enabled = false;
                }
                field("Usuario Seguimiento"; NombreUsuarioSeguimiento)
                {
                    Caption = 'Usuario seguimiento';
                    ApplicationArea = All;
                    ToolTip = 'Usuario que hace el seguimiento de la incidencia.';
                    trigger OnLookup(var Text: Text): Boolean
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        if Page.RunModal(Page::UsuariosGtask, Usuario) = Action::LookupOK then begin
                            NombreUsuarioSeguimiento := Usuario.Nombre + ' ' + Usuario.Apellido;
                            Rec."Usuario Seguimiento" := Usuario."Id Usuario";
                            Rec.Modify();
                            exit(true);
                        end;
                    end;

                    trigger OnValidate()
                    var
                        Usuario: Record UsuariosGtask;
                    begin
                        Usuario.SetRange(Nombre, NombreUsuarioSeguimiento);
                        if Usuario.FindFirst() then begin
                            NombreUsuarioSeguimiento := Usuario.Nombre + ' ' + Usuario.Apellido;
                            Rec."Usuario Seguimiento" := Usuario."Id Usuario";
                            Rec.Modify();
                        end;
                    end;
                }
                field(Id_Usuario_Gtask_Seguimiento; Rec.ID_UsuarioGtask(Rec."Usuario Seguimiento"))
                {
                    Caption = 'ID Usuario Gtask Seguimiento';
                    ApplicationArea = All;
                    ToolTip = 'ID del usuario de seguimiento.';
                    Editable = false;
                    Enabled = false;
                }
                field(Id_Gtask; Rec.Id_Gtask)
                {
                    Caption = 'ID Gtask';
                    ApplicationArea = All;
                    ToolTip = 'ID de la incidencia en Gtask';
                    Editable = false;
                    Enabled = false;
                }
                field("ID_Tarea_Gtask"; Rec."ID Tarea Gtask")
                {
                    Caption = 'ID Tarea Gtask';
                    ApplicationArea = All;
                    ToolTip = 'ID de la tarea en Gtask';
                    Editable = false;
                    Enabled = false;
                }
                field("Comunicado_por_EMT"; Rec."Comunicado por EMT")
                {
                    Caption = 'Comunicado por EMT';
                    ApplicationArea = All;
                    ToolTip = 'Indica si la incidencia fue comunicada por EMT';
                    Editable = false;
                    Enabled = false;
                }
                //Añadir Recurso, nombre y Puntox y puntoy




            }

        }

    }
    actions
    {
        area(Processing)
        {
            action("Ver Ordenes de Trabajo")
            {
                ApplicationArea = All;
                Caption = 'Ver Ordenes de Trabajo';
                Image = List;
                trigger OnAction()
                begin
                    CurrPage.Caption := 'Incidencias y Órdenes de Trabajo';
                    Rec.SetRange("Es Peticion");
                    CurrPage.Update(false);
                end;
            }
            action(Editar)
            {
                ApplicationArea = All;
                Caption = 'Editar';
                Image = Edit;
                trigger OnAction()
                var
                    Gtask: Codeunit Gtask;
                begin
                    if IsPeticion then begin
                        Gtask.AsegurarParteMantenimiento(Rec);
                        Commit();
                        Page.RunModal(Page::"Ordenes Trabajo", Rec);
                    end else
                        Page.RunModal(Page::"Incidencias Taller", Rec);
                end;
            }
            action("Cerrar Incidencia")
            {
                ApplicationArea = All;
                Caption = 'Cerrar Incidencia Gtask';
                Image = Close;
                trigger OnAction()
                var
                    rDet: Record "Incidencias";
                    Gtask: Codeunit "Gtask";
                begin
                    rDet.Get(Rec."No.");
                    Gtask.CreateIncidencia(rDet);
                end;

            }
            action(MensajesWhatsAppLista)
            {
                ApplicationArea = All;
                Caption = 'Mensajes WhatsApp';
                Image = SendTo;
                ToolTip = 'Abre los mensajes de WhatsApp vinculados a la incidencia seleccionada.';
                trigger OnAction()
                var
                    Procesos_GTask: Codeunit Procesos_GTask;
                begin
                    Procesos_GTask.AbrirListaMensajesWhatsAppIncidencia(Rec);
                end;
            }


        }

        area(Promoted)
        {
            actionref(VerOrdenesTrabajo; "Ver Ordenes de Trabajo") { }

            actionref(EditarRef; Editar) { }

            actionref(CerrarIncidencia; "Cerrar Incidencia") { }
            actionref(MensajesWhatsAppListaPromoted; MensajesWhatsAppLista) { }
        }
    }
    var
        NombreUsuario: Text;
        NombreUsuarioAsignado: Text;
        NombreUsuarioSeguimiento: Text;
        UrlPrimeraImagen: Text;
        EstadoTareaTxt: Text;
        IsPeticion: Boolean;

    trigger OnOpenPage()
    begin
        Rec.SetRange("Es Peticion", false);
        Rec.SetRange("Tipo Intervención", Rec."Tipo Intervención"::Correctivo);
    end;

    trigger OnAfterGetRecord()
    var
        UsuarioGtask: Record UsuariosGtask;
    begin
        IsPeticion := Rec."Es Peticion";

        NombreUsuario := '';
        If not IsNullGuid(Rec.Usuario) then begin
            UsuarioGtask.SetRange("Id Usuario", Rec.Usuario);
            If UsuarioGtask.FindFirst() then begin
                NombreUsuario := UsuarioGtask.Nombre + ' ' + UsuarioGtask.Apellido;
            end;
        end;
        NombreUsuarioAsignado := '';
        If not IsNullGuid(Rec."Usuario Asignado") then begin
            UsuarioGtask.SetRange("Id Usuario", Rec."Usuario Asignado");
            If UsuarioGtask.FindFirst() then begin
                NombreUsuarioAsignado := UsuarioGtask.Nombre + ' ' + UsuarioGtask.Apellido;
            end;
        end;
        NombreUsuarioSeguimiento := '';
        if not IsNullGuid(Rec."Usuario Seguimiento") then begin
            UsuarioGtask.SetRange("Id Usuario", Rec."Usuario Seguimiento");
            if UsuarioGtask.FindFirst() then
                NombreUsuarioSeguimiento := UsuarioGtask.Nombre + ' ' + UsuarioGtask.Apellido;
        end;
        UrlPrimeraImagen := GetUrlPrimeraImagen();
        EstadoTareaTxt := ObtenerEstadoTarea();
    end;

    local procedure ObtenerEstadoTarea(): Text
    var
        UserTask: Record "User Task";
    begin
        if Rec.Id_Tarea = 0 then
            exit('');
        if UserTask.Get(Rec.Id_Tarea) then
            exit(Format(UserTask.Estado));
        exit('');
    end;

    local procedure GetUrlPrimeraImagen(): Text
    var
        ImagenesOrdenFijacion: Record "Imagenes Orden fijación";
    begin
        if Rec."Nº Orden" = 0 then
            exit('');

        ImagenesOrdenFijacion.SetRange("Nº Orden", Rec."Nº Orden");
        ImagenesOrdenFijacion.SetRange("Es Incidencia", true);
        ImagenesOrdenFijacion.SetFilter(Url, '<>%1', '');
        ImagenesOrdenFijacion.SetCurrentKey("Nº Orden", "Nº Imagen");
        if ImagenesOrdenFijacion.FindFirst() then
            exit(ImagenesOrdenFijacion.Url)
        else
            exit('');
    end;

}