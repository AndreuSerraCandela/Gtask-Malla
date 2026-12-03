codeunit 7001150 "Config. Plantilla Vallas"
{
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetUpgradeTag()) then
            exit;

        if (CompanyName() = 'Malla Publicidad') or EsEmpresaIbiza()
        then
            ConfigurarPlantillaVallas();

        UpgradeTag.SetUpgradeTag(GetUpgradeTag());
    end;

    local procedure ConfigurarPlantillaVallas()
    var
        Linea: Record "Time Sheet Line";
        Plantilla: Record "Time Sheet Header";
        JobsSetup: Record "Jobs Setup";
        GrupoRegistroProducto: Code[20];
    begin
        if EsEmpresaIbiza() then
            GrupoRegistroProducto := '700000001'
        else
            GrupoRegistroProducto := 'REPVALLAS';

        AsegurarProducto('VALLA-ANGULOS', 'Juegos de ángulos de 8x3 m', 138.90, GrupoRegistroProducto);
        AsegurarProducto('VALLA-VIGAS-IPN', 'Vigas IPN', 146.62, GrupoRegistroProducto);
        AsegurarProducto('VALLA-PANELES', 'Paneles de 3x0,80 m', 34.94, GrupoRegistroProducto);
        AsegurarProducto('VALLA-HORMIGON', 'Hormigonado 3 m3', 184.00, GrupoRegistroProducto);
        AsegurarProducto('VALLA-ALQ-RETRO', 'Alquiler retroexcavadora', 159.00, GrupoRegistroProducto);
        AsegurarProducto('VALLA-TRAS-RETRO', 'Traslado retro, excavación agujeros y traslado taller', 30.50, GrupoRegistroProducto);
        AsegurarProducto('VALLA-MONTAJE', 'Montaje de valla + fijación', 30.50, GrupoRegistroProducto);
        AsegurarProducto('VALLA-GRUA', 'Horas de uso de grúa para montaje', 18.50, GrupoRegistroProducto);
        AsegurarProducto('VALLA-DESPLAZ', 'Desplazamiento y consumibles', 35.00, GrupoRegistroProducto);
        AsegurarProducto('VALLA-VINILO-8X3', 'Producción vinilo laminado 8x3 m', 305.28, GrupoRegistroProducto);
        AsegurarProducto('VALLA-CELOSIA', 'Celosía', 0, GrupoRegistroProducto);
        AsegurarProducto('VALLA-MARCOS', 'Juego de marcos', 0, GrupoRegistroProducto);
        AsegurarProducto('VALLA-PUNTAL', 'Puntal', 50.00, GrupoRegistroProducto);
        AsegurarProducto('VALLA-MANO-OBRA', 'Mano de obra', 0, GrupoRegistroProducto);
        AsegurarProducto('VALLA-TORNILLERIA', 'Tornillería varias', 0, GrupoRegistroProducto);
        AsegurarProducto('VALLA-LINEA-VIDA', 'Líneas de vida', 0, GrupoRegistroProducto);
        AsegurarProducto('VALLA-TORRES', 'Torres', 0, GrupoRegistroProducto);
        AsegurarProducto('VALLA-REV-CEMENTO', 'Sacos de revoco/cemento', 0, GrupoRegistroProducto);

        if not Plantilla.Get(GetPlantillaNo()) then begin
            Plantilla.Init();
            Plantilla."No." := GetPlantillaNo();
            Plantilla.Validate("Resource No.", ObtenerRecursoPlantilla());
            Plantilla."Es Plantilla" := true;
            Plantilla.Tipo := Plantilla.Tipo::Trabajo;
            Plantilla.Description := 'Plantilla Vallas';
            // La migración ya establece el recurso; no debe depender del usuario
            // técnico de la sesión de publicación ni de UsuariosGtask.
            Plantilla.Insert(false);
        end else begin
            Plantilla.Validate("Resource No.", ObtenerRecursoPlantilla());
            Plantilla."Es Plantilla" := true;
            Plantilla.Tipo := Plantilla.Tipo::Trabajo;
            Plantilla.Description := 'Plantilla Vallas';
            Plantilla.Modify(true);
        end;

        Linea.SetRange("Time Sheet No.", GetPlantillaNo());
        Linea.DeleteAll(true);
        CrearLineaPlantilla(10000, 'VALLA-ANGULOS', 'Juegos de ángulos de 8x3 m', 138.90);
        CrearLineaPlantilla(20000, 'VALLA-VIGAS-IPN', 'Vigas IPN', 146.62);
        CrearLineaPlantilla(30000, 'VALLA-PANELES', 'Paneles de 3x0,80 m', 34.94);
        CrearLineaPlantilla(40000, 'VALLA-HORMIGON', 'Hormigonado 3 m3', 184.00);
        CrearLineaPlantilla(50000, 'VALLA-ALQ-RETRO', 'Alquiler retroexcavadora', 159.00);
        CrearLineaPlantilla(60000, 'VALLA-TRAS-RETRO', 'Traslado retro, excavación agujeros y traslado taller', 30.50);
        CrearLineaPlantilla(70000, 'VALLA-MONTAJE', 'Montaje de valla + fijación', 30.50);
        CrearLineaPlantilla(80000, 'VALLA-GRUA', 'Horas de uso de grúa para montaje', 18.50);
        CrearLineaPlantilla(90000, 'VALLA-DESPLAZ', 'Desplazamiento y consumibles', 35.00);
        CrearLineaPlantilla(100000, 'VALLA-VINILO-8X3', 'Producción vinilo laminado 8x3 m', 305.28);
        CrearLineaPlantilla(110000, 'VALLA-CELOSIA', 'Celosía', 0);
        CrearLineaPlantilla(120000, 'VALLA-MARCOS', 'Juego de marcos', 0);
        CrearLineaPlantilla(130000, 'VALLA-PUNTAL', 'Puntal', 50.00);
        CrearLineaPlantilla(140000, 'VALLA-MANO-OBRA', 'Mano de obra', 0);
        CrearLineaPlantilla(150000, 'VALLA-TORNILLERIA', 'Tornillería varias', 0);
        CrearLineaPlantilla(160000, 'VALLA-LINEA-VIDA', 'Líneas de vida', 0);
        CrearLineaPlantilla(170000, 'VALLA-TORRES', 'Torres', 0);
        CrearLineaPlantilla(180000, 'VALLA-REV-CEMENTO', 'Sacos de revoco/cemento', 0);

        JobsSetup.Get();
        JobsSetup."Plantilla Vallas" := GetPlantillaNo();
        JobsSetup.Modify(true);
    end;

    local procedure AsegurarProducto(NoProducto: Code[20]; Descripcion: Text[100]; Precio: Decimal; GrupoRegistroProducto: Code[20])
    var
        Producto: Record Item;
    begin
        if not Producto.Get(NoProducto) then begin
            Producto.Init();
            Producto."No." := NoProducto;
            Producto.Description := Descripcion;
            Producto.Type := Producto.Type::"Non-Inventory";
            Producto.Insert(true);
        end;

        Producto.Validate(Description, Descripcion);
        Producto.Validate(Type, Producto.Type::"Non-Inventory");
        Producto.Validate("Base Unit of Measure", 'UNIDAD');
        Producto.Validate("Gen. Prod. Posting Group", GrupoRegistroProducto);
        Producto.Validate("VAT Prod. Posting Group", 'GENERAL21');
        Producto.Validate("Unit Price", Precio);
        Producto.Modify(true);
    end;

    local procedure CrearLineaPlantilla(NumeroLinea: Integer; NoProducto: Code[20]; Descripcion: Text[80]; Precio: Decimal)
    var
        Linea: Record "Time Sheet Line";
    begin
        Linea.Init();
        Linea."Time Sheet No." := GetPlantillaNo();
        Linea."Line No." := NumeroLinea;
        Linea.Tipo := Linea.Tipo::Producto;
        Linea.No := NoProducto;
        Linea.Descripcion := Descripcion;
        Linea.Unidad := 'UNIDAD';
        Linea.Cantidad := 0;
        Linea.Precio := Precio;
        Linea.Dto := 0;
        Linea.Importe := 0;
        Linea.Insert(true);
    end;

    local procedure ObtenerRecursoPlantilla(): Code[20]
    var
        Recurso: Record Resource;
    begin
        if CompanyName() = 'Malla Publicidad' then begin
            if Recurso.Get('000000050') and not Recurso.Blocked then
                exit(Recurso."No.");
        end else
            if EsEmpresaIbiza() then
                if Recurso.Get('DESPLAZAMIENTOS') and not Recurso.Blocked then
                    exit(Recurso."No.");

        Recurso.Reset();
        Recurso.SetRange(Blocked, false);
        Recurso.SetRange(Type, Recurso.Type::Person);
        if Recurso.FindFirst() then
            exit(Recurso."No.");

        Recurso.SetRange(Type);
        if Recurso.FindFirst() then
            exit(Recurso."No.");

        Error('No existe ningún recurso activo para asignar a la plantilla VALLAS en la empresa %1.', CompanyName());
    end;

    local procedure EsEmpresaIbiza(): Boolean
    begin
        exit(StrPos(UpperCase(CompanyName()), 'IBIZA PUBLICIDAD') = 1);
    end;

    local procedure GetPlantillaNo(): Code[20]
    begin
        exit('VALLAS');
    end;

    local procedure GetUpgradeTag(): Code[250]
    begin
        exit('TASK-MALLA-VALLAS-20261118-V4');
    end;
}
