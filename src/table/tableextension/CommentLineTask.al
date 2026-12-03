tableextension 80005 "CommentLineTask" extends "Comment Line"
{
    fields
    {
        field(50010; "Fecha Cobro/Proxima Gestión"; Date)
        {
            Caption = 'Fecha Cobro/Próxima Gestión';
            DataClassification = CustomerContent;

            trigger OnValidate()
            begin
                CrearOActualizarRecordatorio();
            end;
        }
        field(50011; "Id Tarea Recordatorio"; Integer)
        {
            Caption = 'Id Tarea Recordatorio';
            DataClassification = CustomerContent;
            Editable = false;
        }
    }

    procedure CrearOActualizarRecordatorio()
    var
        UserTask: Record "User Task";
        Miembros: Record "User Task Group Member";
        GrupoTareas: Record "User Task Group";
        Customer: Record Customer;
        User: Record User;
        Gtask: Codeunit GTask;
        ProcesosGTask: Codeunit Procesos_GTask;
        Categoria: Code[20];
        Responsable: Guid;
        Supervisor: Guid;
        Departamento: Text[20];
        EmailResponsable: Text;
        EmailSupervisor: Text;
        ListaCorreos: Text;

    begin
        if Rec."Fecha Cobro/Proxima Gestión" = 0D then
            exit;

        if not EsAnotacionCliente() then
            exit;
        if not Customer.Get(Rec."No.") then
            Error('No se ha encontrado el cliente %1 en la empresa %2.', Rec."No.", CompanyName);

        if (Rec."Id Tarea Recordatorio" <> 0) and UserTask.Get(Rec."Id Tarea Recordatorio") then begin
            AplicarDatosCliente(UserTask, Customer);
            UserTask."Start DateTime" := CreateDateTime(Rec."Fecha Cobro/Proxima Gestión", 080000T);
            UserTask."Due DateTime" := CreateDateTime(Rec."Fecha Cobro/Proxima Gestión", 130000T);
            UserTask.Modify(true);
            if UserTask.Id_Tarea <> '' then
                Gtask.ActualizarVencimientoTarea(UserTask);
            exit;
        end;

        Categoria := 'RECORDATORIO';
        if not GrupoTareas.Get(Categoria) then begin
            GrupoTareas.Init();
            GrupoTareas.Code := Categoria;
            GrupoTareas.Description := Categoria;
            GrupoTareas.Insert(true);
        end;

        Miembros.SetRange("User Task Group Code", Categoria);
        Miembros.SetRange(Responsable, true);
        if not Miembros.FindFirst() then begin
            Miembros.ChangeCompany('Malla Publicidad');
            Miembros.SetRange("User Task Group Code", Categoria);
            Miembros.SetRange(Responsable, true);
        end;
        if not Miembros.FindFirst() then
            Error('Indique el responsable en la categoría %1.', Categoria);
        Departamento := CopyStr(Miembros.Departamento, 1, MaxStrLen(Departamento));
        if Departamento = '' then
            Error('Indique el departamento en el responsable de la categoría %1.', Categoria);

        UserTask.Init();
        User.Get(UserSecurityId());
        ProcesosGTask.DevuelveSupervisoryResponsable(
            Responsable, Supervisor, Departamento, Departamento, Categoria,
            EmailResponsable, EmailSupervisor, User, UserTask, ListaCorreos);
        AplicarDatosCliente(UserTask, Customer);
        UserTask.Estado := UserTask.Estado::Pendiente;
        UserTask.Validate("Created DateTime", CurrentDateTime);
        UserTask."Start DateTime" := CreateDateTime(Rec."Fecha Cobro/Proxima Gestión", 080000T);
        UserTask."Due DateTime" := CreateDateTime(Rec."Fecha Cobro/Proxima Gestión", 130000T);
        UserTask.Validate(Priority, UserTask.Priority::Normal);
        UserTask.Insert(true);
        UserTask."No." := Format(UserTask.ID);
        UserTask.Modify(true);
        Rec."Id Tarea Recordatorio" := UserTask.ID;
        Gtask.CrearTareaTecnico('', UserTask, UserTask.Departamento, UserTask.Servicio, false);
    end;

    procedure RepararVinculoRecordatorio()
    var
        UserTask: Record "User Task";
        Customer: Record Customer;
    begin
        if not EsAnotacionCliente() then
            exit;
        if (Rec."Id Tarea Recordatorio" = 0) or
           not UserTask.Get(Rec."Id Tarea Recordatorio")
        then
            exit;
        if not Customer.Get(Rec."No.") then
            Error('No se ha encontrado el cliente %1 en la empresa %2.', Rec."No.", CompanyName);

        AplicarDatosCliente(UserTask, Customer);
        UserTask.Modify(true);
    end;

    local procedure AplicarDatosCliente(var UserTask: Record "User Task"; Customer: Record Customer)
    var
        Contexto: Text;
    begin
        Contexto := CompanyName + ' · ' + Customer."No." + ' · ' + Customer.Name;
        UserTask.Validate(
            Title,
            CopyStr('Recordatorio ' + Contexto + ' · ' + Rec.Comment, 1, MaxStrLen(UserTask.Title)));
        UserTask.SetDescription(Contexto + ' · ' + Rec.Comment);
        UserTask.EmpresaTarea := CopyStr(CompanyName, 1, MaxStrLen(UserTask.EmpresaTarea));
        UserTask."Object Type" := UserTask."Object Type"::Page;
        UserTask."Object ID" := Page::"Customer Card";
        UserTask.Id_record := Customer.RecordId;
    end;

    local procedure EsAnotacionCliente(): Boolean
    begin
        exit(
            (Rec."Table Name" = Rec."Table Name"::Customer) or
            ((Rec."Table Name" = Rec."Table Name"::Anotaciones) and not Rec.Proveedor));
    end;
}
