defmodule SpedEfd.GoldenDocument do
  @moduledoc false
  # The document behind test/fixtures/efd_golden.txt.

  def build do
    %{
      header: %{
        cod_ver: "020",
        cod_fin: 0,
        dt_ini: ~D[2026-01-01],
        dt_fin: ~D[2026-01-31],
        nome: "ACME COMERCIO LTDA",
        cnpj: "11222333000181",
        uf: "SP",
        ie: "110042490114",
        cod_mun: 3_550_308,
        ind_perfil: "B",
        ind_ativ: 1
      },
      company: %{
        fantasia: "ACME",
        cep: "01310100",
        end: "Avenida Paulista",
        num: "1000",
        bairro: "Bela Vista",
        fone: "1133334444",
        email: "contato@acme.com.br"
      },
      accountant: %{
        nome: "JOAO DA SILVA",
        cpf: "52998224725",
        crc: "1SP123456/O-0",
        email: "contador@exemplo.com.br",
        cod_mun: 3_550_308
      },
      participants: [
        %{
          cod_part: "CLI001",
          nome: "COMERCIAL JOSÉ LTDA",
          cod_pais: 1058,
          cnpj: "45997418000153",
          cod_mun: 3_304_557,
          end: "Rua das Flores",
          num: "10",
          bairro: "Centro"
        }
      ],
      units: [%{unid: "UN", descr: "Unidade"}],
      items: [
        %{
          cod_item: "PROD001",
          descr_item: "Parafuso sextavado",
          cod_barra: "7891234567895",
          unid_inv: "UN",
          tipo_item: "00",
          cod_ncm: "73181500",
          cod_gen: "73",
          aliq_icms: Decimal.new("18")
        }
      ],
      documents: [
        %{
          ind_oper: "1",
          ind_emit: "0",
          cod_part: "CLI001",
          cod_mod: "55",
          cod_sit: "00",
          ser: "1",
          num_doc: 1234,
          chv_nfe: "35260111222333000181550010000012341000012343",
          dt_doc: ~D[2026-01-15],
          dt_e_s: ~D[2026-01-15],
          vl_doc: Decimal.new("1000.00"),
          ind_pgto: "0",
          vl_desc: 0,
          vl_abat_nt: 0,
          vl_merc: Decimal.new("1000.00"),
          ind_frt: "9",
          vl_frt: 0,
          vl_seg: 0,
          vl_out_da: 0,
          vl_bc_icms: Decimal.new("1000.00"),
          vl_icms: Decimal.new("180.00"),
          vl_bc_icms_st: 0,
          vl_icms_st: 0,
          vl_ipi: 0,
          vl_pis: Decimal.new("6.50"),
          vl_cofins: Decimal.new("30.00"),
          vl_pis_st: 0,
          vl_cofins_st: 0,
          items: [
            %{
              num_item: 1,
              cod_item: "PROD001",
              qtd: Decimal.new("10"),
              unid: "UN",
              vl_item: Decimal.new("1000.00"),
              ind_mov: "0",
              cst_icms: "000",
              cfop: 5102,
              vl_bc_icms: Decimal.new("1000.00"),
              aliq_icms: Decimal.new("18"),
              vl_icms: Decimal.new("180.00"),
              cst_pis: "01",
              vl_bc_pis: Decimal.new("1000.00"),
              aliq_pis: Decimal.new("0.65"),
              vl_pis: Decimal.new("6.50"),
              cst_cofins: "01",
              vl_bc_cofins: Decimal.new("1000.00"),
              aliq_cofins: Decimal.new("3"),
              vl_cofins: Decimal.new("30.00")
            }
          ],
          analytics: [
            %{
              cst_icms: "000",
              cfop: "5102",
              aliq_icms: Decimal.new("18"),
              vl_opr: Decimal.new("1000.00"),
              vl_bc_icms: Decimal.new("1000.00"),
              vl_icms: Decimal.new("180.00"),
              vl_bc_icms_st: 0,
              vl_icms_st: 0,
              vl_red_bc: 0,
              vl_ipi: 0
            }
          ]
        },
        %{
          ind_oper: "1",
          ind_emit: "0",
          cod_part: "CLI001",
          cod_mod: "55",
          cod_sit: "00",
          ser: "1",
          num_doc: 1235,
          chv_nfe: "35260111222333000181550010000012351000012355",
          dt_doc: ~D[2026-01-18],
          dt_e_s: ~D[2026-01-18],
          vl_doc: Decimal.new("200.00"),
          ind_pgto: "0",
          vl_desc: 0,
          vl_abat_nt: 0,
          vl_merc: Decimal.new("200.00"),
          ind_frt: "9",
          vl_frt: 0,
          vl_seg: 0,
          vl_out_da: 0,
          vl_bc_icms: Decimal.new("200.00"),
          vl_icms: Decimal.new("24.00"),
          vl_bc_icms_st: 0,
          vl_icms_st: 0,
          vl_ipi: 0,
          vl_pis: 0,
          vl_cofins: 0,
          vl_pis_st: 0,
          vl_cofins_st: 0,
          difal: %{
            vl_fcp_uf_dest: Decimal.new("4.00"),
            vl_icms_uf_dest: Decimal.new("16.00"),
            vl_icms_uf_rem: 0
          },
          analytics: [
            %{
              cst_icms: "000",
              cfop: "6108",
              aliq_icms: Decimal.new("12"),
              vl_opr: Decimal.new("200.00"),
              vl_bc_icms: Decimal.new("200.00"),
              vl_icms: Decimal.new("24.00"),
              vl_bc_icms_st: 0,
              vl_icms_st: 0,
              vl_red_bc: 0,
              vl_ipi: 0
            }
          ]
        }
      ],
      transport_documents: [
        %{
          ind_oper: "1",
          ind_emit: "0",
          cod_part: "CLI001",
          cod_mod: "57",
          cod_sit: "00",
          ser: "001",
          num_doc: 4321,
          chv_cte: "35260111222333000181570010000043211000043211",
          dt_doc: ~D[2026-01-20],
          dt_a_p: ~D[2026-01-20],
          tp_cte: 0,
          vl_doc: Decimal.new("500.00"),
          vl_desc: 0,
          ind_frt: "1",
          vl_serv: Decimal.new("500.00"),
          vl_bc_icms: Decimal.new("500.00"),
          vl_icms: Decimal.new("60.00"),
          vl_nt: 0,
          cod_mun_orig: 3_550_308,
          cod_mun_dest: 3_304_557,
          difal: %{
            vl_fcp_uf_dest: Decimal.new("10.00"),
            vl_icms_uf_dest: Decimal.new("40.00"),
            vl_icms_uf_rem: 0
          },
          analytics: [
            %{
              cst_icms: "000",
              cfop: "6353",
              aliq_icms: Decimal.new("12"),
              vl_opr: Decimal.new("500.00"),
              vl_bc_icms: Decimal.new("500.00"),
              vl_icms: Decimal.new("60.00"),
              vl_red_bc: 0
            }
          ]
        }
      ],
      assessments: [
        %{
          dt_ini: ~D[2026-01-01],
          dt_fin: ~D[2026-01-31],
          icms: %{
            vl_tot_debitos: Decimal.new("264.00"),
            vl_aj_debitos: 0,
            vl_tot_aj_debitos: Decimal.new("10.00"),
            vl_estornos_cred: 0,
            vl_tot_creditos: 0,
            vl_aj_creditos: 0,
            vl_tot_aj_creditos: 0,
            vl_estornos_deb: 0,
            vl_sld_credor_ant: 0,
            vl_sld_apurado: Decimal.new("274.00"),
            vl_tot_ded: 0,
            vl_icms_recolher: Decimal.new("274.00"),
            vl_sld_credor_transportar: 0,
            deb_esp: 0,
            adjustments: [
              %{
                cod_aj_apur: "SP000001",
                descr_compl_aj: "Outros debitos",
                vl_aj_apur: Decimal.new("10.00")
              }
            ],
            obligations: [
              %{
                cod_or: "000",
                vl_or: Decimal.new("274.00"),
                dt_vcto: ~D[2026-02-10],
                cod_rec: "046-2",
                mes_ref: "012026"
              }
            ]
          }
        }
      ],
      st_assessments: [
        %{
          uf: "RJ",
          dt_ini: ~D[2026-01-01],
          dt_fin: ~D[2026-01-31],
          icms_st: %{
            ind_mov_st: "1",
            vl_sld_cred_ant_st: 0,
            vl_devol_st: 0,
            vl_ressarc_st: 0,
            vl_out_cred_st: 0,
            vl_aj_creditos_st: 0,
            vl_retencao_st: Decimal.new("100.00"),
            vl_out_deb_st: Decimal.new("20.00"),
            vl_aj_debitos_st: 0,
            vl_sld_dev_ant_st: Decimal.new("120.00"),
            vl_deducoes_st: 0,
            vl_icms_recol_st: Decimal.new("120.00"),
            vl_sld_cred_st_transportar: 0,
            deb_esp_st: 0,
            adjustments: [
              %{
                cod_aj_apur: "RJ100001",
                descr_compl_aj: "Outros debitos ST",
                vl_aj_apur: Decimal.new("20.00")
              }
            ],
            obligations: [
              %{
                cod_or: "001",
                vl_or: Decimal.new("120.00"),
                dt_vcto: ~D[2026-02-10],
                cod_rec: "100050",
                mes_ref: "012026"
              }
            ]
          }
        }
      ],
      difal_assessments: [
        %{
          uf: "RJ",
          dt_ini: ~D[2026-01-01],
          dt_fin: ~D[2026-01-31],
          difal: %{
            ind_mov_fcp_difal: "1",
            vl_sld_cred_ant_difal: 0,
            vl_tot_debitos_difal: Decimal.new("56.00"),
            vl_out_deb_difal: 0,
            vl_tot_creditos_difal: 0,
            vl_out_cred_difal: 0,
            vl_sld_dev_ant_difal: Decimal.new("56.00"),
            vl_deducoes_difal: 0,
            vl_recol_difal: Decimal.new("56.00"),
            vl_sld_cred_transportar_difal: 0,
            deb_esp_difal: 0,
            vl_sld_cred_ant_fcp: 0,
            vl_tot_deb_fcp: Decimal.new("14.00"),
            vl_out_deb_fcp: 0,
            vl_tot_cred_fcp: 0,
            vl_out_cred_fcp: 0,
            vl_sld_dev_ant_fcp: Decimal.new("14.00"),
            vl_deducoes_fcp: 0,
            vl_recol_fcp: Decimal.new("14.00"),
            vl_sld_cred_transportar_fcp: 0,
            deb_esp_fcp: 0,
            obligations: [
              %{
                cod_or: "006",
                vl_or: Decimal.new("70.00"),
                dt_vcto: ~D[2026-02-10],
                cod_rec: "100129",
                mes_ref: "012026"
              }
            ]
          }
        }
      ],
      inventories: [
        %{
          dt_inv: ~D[2026-01-31],
          vl_inv: Decimal.new("150.00"),
          mot_inv: "01",
          items: [
            %{
              cod_item: "PROD001",
              unid: "UN",
              qtd: Decimal.new("10.000"),
              vl_unit: Decimal.new("5.000000"),
              vl_item: Decimal.new("50.00"),
              ind_prop: "0",
              cod_cta: "1.1.03.01",
              vl_item_ir: Decimal.new("48.50")
            },
            %{
              cod_item: "PROD001",
              unid: "UN",
              qtd: Decimal.new("4.000"),
              vl_unit: Decimal.new("25.000000"),
              vl_item: Decimal.new("100.00"),
              ind_prop: "2",
              cod_part: "CLI001",
              txt_compl: "Consignado"
            }
          ]
        }
      ],
      indicators:
        Map.new(
          ~w(ind_exp ind_ccrf ind_comb ind_usina ind_va ind_ee ind_cart ind_form ind_aer
                             ind_giaf1 ind_giaf3 ind_giaf4 ind_rest_ressarc_compl_icms)a,
          &{&1, "N"}
        )
    }
  end
end
