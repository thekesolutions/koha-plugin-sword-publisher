$(document).ready(function () {
  var S = SWORD_STRINGS;

  // Only run on biblio detail page
  var biblio_id = $('input[type="hidden"][name="bib"]').val();
  if (!biblio_id) return;

  // Inject the Publish button
  $("#toolbar").append(
    '<div class="btn-group">' +
      '<a class="btn btn-default" id="sword-publish-btn">' +
      '<i class="fa fa-upload"></i> ' + S.btn_publish + '</a></div>',
  );

  // Inject the modal HTML
  $("body").append(
    '<div id="sword-modal" class="sword-modal-overlay" style="display:none">' +
      '  <div class="sword-modal-content">' +
      '    <div class="sword-modal-header">' +
      "      <h3>" + S.modal_title + "</h3>" +
      '      <button type="button" class="sword-modal-close">&times;</button>' +
      "    </div>" +
      '    <div class="sword-modal-body">' +
      '      <div id="sword-step-1" class="sword-step">' +
      '        <label for="sword-target-select">' + S.select_target + '</label>' +
      '        <select id="sword-target-select" class="form-control">' +
      '          <option value="">' + S.select_placeholder + '</option>' +
      "        </select>" +
      "      </div>" +
      '      <div id="sword-step-2" class="sword-step" style="display:none">' +
      "        <label>" + S.select_collection + "</label>" +
      '        <input type="text" id="sword-collection-filter" class="form-control sword-filter-input" placeholder="' + S.filter_placeholder + '" style="display:none" />' +
      '        <div id="sword-collections-tree"></div>' +
      "      </div>" +
      '      <div id="sword-step-3" class="sword-step" style="display:none">' +
      "        <label>" + S.label_metadata + "</label>" +
      '        <table class="table table-striped table-condensed" id="sword-preview-table">' +
      "          <thead><tr><th>" + S.col_element + "</th><th>" + S.col_value + "</th></tr></thead>" +
      '          <tbody id="sword-preview-body"></tbody>' +
      "        </table>" +
      "      </div>" +
      '      <div id="sword-step-4" class="sword-step" style="display:none">' +
      '        <p><strong>' + S.label_target + '</strong> <span id="sword-selected-target-name"></span></p>' +
      '        <p><strong>' + S.label_collection + '</strong> <span id="sword-selected-collection-name"></span></p>' +
      '        <label>' + S.label_upload + '</label>' +
      '        <input type="file" id="sword-file-input" class="form-control" multiple />' +
      '        <ul id="sword-file-list" class="list-group" style="margin-top:10px"></ul>' +
      "      </div>" +
      '      <div id="sword-step-5" class="sword-step" style="display:none">' +
      '        <p><strong>' + S.label_target + '</strong> <span id="sword-confirm-target"></span></p>' +
      '        <p><strong>' + S.label_collection + '</strong> <span id="sword-confirm-collection"></span></p>' +
      '        <p><strong>' + S.label_files + '</strong> <span id="sword-confirm-files"></span></p>' +
      "      </div>" +
      '      <div id="sword-step-result" class="sword-step" style="display:none">' +
      '        <div id="sword-result-content"></div>' +
      "      </div>" +
      '      <div id="sword-loading" style="display:none">' +
      '        <i class="fa fa-spinner fa-spin"></i> ' + S.loading +
      "      </div>" +
      "    </div>" +
      '    <div class="sword-modal-footer">' +
      '      <button id="sword-url-save-close" class="btn btn-primary" style="display:none">' +
      '        <i class="fa fa-save"></i> ' + S.btn_save_url_close + '</button>' +
      '      <button id="sword-submit-btn" class="btn btn-primary" style="display:none">' +
      '        <i class="fa fa-paper-plane"></i> ' + S.btn_deposit + '</button>' +
      '      <button id="sword-upload-continue" class="btn btn-primary" style="display:none">' +
      '        <i class="fa fa-arrow-right"></i> ' + S.btn_continue + '</button>' +
      '      <button id="sword-preview-continue" class="btn btn-primary" style="display:none">' +
      '        <i class="fa fa-arrow-right"></i> ' + S.btn_continue + '</button>' +
      '      <button id="sword-close-btn" class="btn btn-default" style="display:none">' + S.btn_close + '</button>' +
      '      <button id="sword-cancel-btn" class="btn btn-default">' + S.btn_cancel + '</button>' +
      "    </div>" +
      "  </div>" +
      "</div>",
  );

  var state = {
    target_id: null,
    target_name: null,
    target_type: null,
    collection_iri: null,
    collection_name: null,
    files: [],
  };

  // Open modal
  $("#sword-publish-btn").on("click", function () {
    resetModal();
    $("#sword-modal").show();
    loadTargets();
  });

  // Close modal
  function closeModal() {
    $("#sword-modal").hide();
  }

  $(".sword-modal-close, #sword-cancel-btn, #sword-close-btn").on(
    "click",
    closeModal,
  );

  // Close on overlay click
  $("#sword-modal").on("click", function (e) {
    if ($(e.target).hasClass("sword-modal-overlay")) {
      closeModal();
    }
  });

  // Target selected
  $("#sword-target-select").on("change", function () {
    var selected = $(this).find(":selected");
    state.target_id = selected.val();
    state.target_name = selected.text();
    state.target_type = selected.data("type");

    if (state.target_id) {
      if (state.target_type === "dspace") {
        loadDSpaceTree(state.target_id);
      } else {
        loadCollections(state.target_id);
      }
    }
  });

  // Submit deposit
  $("#sword-submit-btn").on("click", function () {
    submitDeposit();
  });

  function resetModal() {
    state = {
      target_id: null,
      target_name: null,
      target_type: null,
      collection_iri: null,
      collection_name: null,
      files: [],
    };
    $("#sword-target-select").val("");
    $(".sword-step").hide();
    $("#sword-step-1").show();
    $("#sword-loading").hide();
    $("#sword-file-input").val("");
    $("#sword-file-list").empty();
    $("#sword-collection-filter").val("").hide();
    showFooter("cancel");
  }

  function showFooter(mode) {
    $(
      "#sword-cancel-btn, #sword-close-btn, #sword-url-save-close, #sword-preview-continue, #sword-upload-continue, #sword-submit-btn",
    ).hide();
    if (mode === "cancel") {
      $("#sword-cancel-btn").show();
    } else if (mode === "close") {
      $("#sword-close-btn").show();
    } else if (mode === "url") {
      $("#sword-url-save-close, #sword-close-btn").show();
    } else if (mode === "preview") {
      $("#sword-preview-continue, #sword-cancel-btn").show();
    } else if (mode === "upload") {
      $("#sword-upload-continue, #sword-cancel-btn").show();
    } else if (mode === "deposit") {
      $("#sword-submit-btn, #sword-cancel-btn").show();
    }
  }

  function loadTargets() {
    showLoading();
    $.ajax({
      url: "/api/v1/contrib/sword/targets/dropdown",
      method: "GET",
      success: function (data) {
        hideLoading();
        var select = $("#sword-target-select");
        select.find("option:not(:first)").remove();
        $.each(data, function (i, target) {
          select.append(
            $("<option>")
              .val(target.target_id)
              .data("type", target.type)
              .text(target.name + " (" + target.type + ")"),
          );
        });
      },
      error: function () {
        hideLoading();
        showError(S.error_targets);
      },
    });
  }

  function selectCollection(link) {
    state.collection_iri = link.data("href");
    state.collection_name = link.data("title");
    $(".sword-node-label").removeClass("selected");
    link.addClass("selected");
    showStep3();
  }

  function buildCollectionNode(col, target_id) {
    var li = $("<li>");
    var node = $("<div>").addClass("sword-node");
    var hasSubs = col.sub_services && col.sub_services.length;

    if (hasSubs) {
      var toggle = $("<button>").addClass("sword-node-toggle").html("&#9654;");
      node.append(toggle);
    }

    var label = $("<a>")
      .attr("href", "#")
      .addClass("sword-node-label")
      .text(col.title)
      .data("href", col.href)
      .data("title", col.title);

    if (col.abstract) label.attr("title", col.abstract);

    label.on("click", function (e) {
      e.preventDefault();
      selectCollection($(this));
    });

    node.append(label);
    li.append(node);

    if (hasSubs) {
      var childList = $("<ul>").addClass("sword-tree").hide();
      li.append(childList);

      var loaded = false;
      toggle.on("click", function () {
        if (loaded) {
          childList.toggle();
          toggle.html(childList.is(":visible") ? "&#9660;" : "&#9654;");
          return;
        }

        toggle.html('<i class="fa fa-spinner fa-spin"></i>');
        var urls = col.sub_services;
        var pending = urls.length;

        $.each(urls, function (k, url) {
          $.ajax({
            url:
              "/api/v1/contrib/sword/targets/" +
              encodeURIComponent(target_id) +
              "/sub-collections",
            method: "POST",
            contentType: "application/json",
            data: JSON.stringify({ url: url }),
            success: function (workspaces) {
              $.each(workspaces, function (m, ws) {
                $.each(ws.collections, function (n, subCol) {
                  childList.append(buildCollectionNode(subCol, target_id));
                });
              });
            },
            complete: function () {
              pending--;
              if (pending === 0) {
                loaded = true;
                childList.show();
                toggle.html("&#9660;");
              }
            },
          });
        });
      });
    }

    return li;
  }

  function loadCollections(target_id) {
    showLoading();
    $("#sword-step-2").hide();
    $.ajax({
      url:
        "/api/v1/contrib/sword/targets/" +
        encodeURIComponent(target_id) +
        "/collections",
      method: "GET",
      success: function (workspaces) {
        hideLoading();
        var tree = $("#sword-collections-tree");
        tree.empty();

        $.each(workspaces, function (i, ws) {
          var wsDiv = $("<div>").addClass("sword-workspace");
          var wsTitle = $("<div>").addClass("sword-workspace-title");
          wsTitle.append($("<i>").addClass("fa fa-folder-open"));
          wsTitle.append(document.createTextNode(ws.title));
          wsDiv.append(wsTitle);

          var list = $("<ul>").addClass("sword-tree");
          $.each(ws.collections, function (j, col) {
            list.append(buildCollectionNode(col, target_id));
          });

          wsDiv.append(list);
          tree.append(wsDiv);
        });

        showFilterAndStep2();
      },
      error: function () {
        hideLoading();
        showError(S.error_collections);
      },
    });
  }

  function loadDSpaceTree(target_id) {
    showLoading();
    $("#sword-step-2").hide();
    $.ajax({
      url:
        "/api/v1/contrib/sword/targets/" +
        encodeURIComponent(target_id) +
        "/community-tree",
      method: "GET",
      success: function (tree) {
        hideLoading();
        var container = $("#sword-collections-tree");
        container.empty();

        var list = $("<ul>").addClass("sword-tree");
        $.each(tree, function (i, node) {
          list.append(buildDSpaceNode(node));
        });
        container.append(list);

        showFilterAndStep2();
      },
      error: function () {
        hideLoading();
        // Fallback to flat SWORD list
        loadCollections(target_id);
      },
    });
  }

  function buildDSpaceNode(node) {
    var li = $("<li>");
    var div = $("<div>").addClass("sword-node");

    if (node.type === "community") {
      var toggle = $("<button>").addClass("sword-node-toggle").html("&#9660;");
      div.append(toggle);
      div.append($("<span>").addClass("sword-community-label").text(node.name));
      li.append(div);

      var childList = $("<ul>").addClass("sword-tree");
      $.each(node.children || [], function (i, child) {
        childList.append(buildDSpaceNode(child));
      });
      li.append(childList);

      toggle.on("click", function () {
        childList.toggle();
        toggle.html(childList.is(":visible") ? "&#9660;" : "&#9654;");
      });
    } else {
      var label = $("<a>")
        .attr("href", "#")
        .addClass("sword-node-label")
        .text(node.name)
        .data("href", node.href)
        .data("title", node.name);

      label.on("click", function (e) {
        e.preventDefault();
        selectCollection($(this));
      });

      div.append(label);
      li.append(div);
    }

    return li;
  }

  function showFilterAndStep2() {
    var filter = $("#sword-collection-filter");
    filter.show().val("");
    $("#sword-step-2").show();

    filter.off("input").on("input", function () {
      var term = $(this).val().toLowerCase();
      if (!term) {
        // Show everything
        $("#sword-collections-tree li").show();
        $("#sword-collections-tree .sword-workspace").show();
        return;
      }
      // Hide all, then show matches and their ancestors
      $("#sword-collections-tree li").hide();
      $("#sword-collections-tree .sword-workspace").hide();
      $("#sword-collections-tree .sword-node-label, #sword-collections-tree .sword-community-label").each(function () {
        if ($(this).text().toLowerCase().indexOf(term) !== -1) {
          $(this).closest("li").show();
          $(this).closest("li").parents("li").show();
          $(this).closest(".sword-workspace").show();
        }
      });
    });
  }

  function showStep3() {
    showLoading();
    $.ajax({
      url:
        "/api/v1/contrib/sword/biblios/" +
        biblio_id +
        "/metadata-preview?target_id=" +
        encodeURIComponent(state.target_id),
      method: "GET",
      success: function (fields) {
        hideLoading();
        var tbody = $("#sword-preview-body");
        tbody.empty();
        $.each(fields, function (i, f) {
          tbody.append(
            "<tr><td>" +
              $("<span>").text(f.element).html() +
              "</td><td>" +
              $("<span>").text(f.value).html() +
              "</td></tr>",
          );
        });
        $("#sword-step-3").show();
        showFooter("preview");
      },
      error: function () {
        hideLoading();
        showError(S.error_metadata);
      },
    });
  }

  $("#sword-preview-continue").on("click", function () {
    $("#sword-step-3").hide();
    showStep4();
  });

  function showStep4() {
    $("#sword-selected-target-name").text(state.target_name);
    $("#sword-selected-collection-name").text(state.collection_name);
    $("#sword-step-4").show();
    showFooter("upload");
  }

  // File bundle management
  $("#sword-file-input").on("change", function () {
    var input = this;
    for (var i = 0; i < input.files.length; i++) {
      state.files.push(input.files[i]);
    }
    $(this).val("");
    renderFileList();
  });

  function renderFileList() {
    var list = $("#sword-file-list");
    list.empty();
    $.each(state.files, function (i, file) {
      var size = (file.size / 1024).toFixed(1) + " KB";
      var item = $("<li>").addClass("list-group-item").css({ display: "flex", "justify-content": "space-between", "align-items": "center" });
      item.append($("<span>").text(file.name + " (" + size + ")"));
      var removeBtn = $("<button>").addClass("btn btn-xs btn-danger").html('<i class="fa fa-times"></i>').data("index", i);
      removeBtn.on("click", function () {
        state.files.splice($(this).data("index"), 1);
        renderFileList();
      });
      item.append(removeBtn);
      list.append(item);
    });
  }

  $("#sword-upload-continue").on("click", function () {
    $("#sword-step-4").hide();
    showStep5();
  });

  function showStep5() {
    $("#sword-confirm-target").text(state.target_name);
    $("#sword-confirm-collection").text(state.collection_name);
    $("#sword-confirm-files").text(
      state.files.length ? state.files.map(function (f) { return f.name; }).join(", ") : S.no_files
    );
    $("#sword-step-5").show();
    showFooter("deposit");
  }

  function submitDeposit() {
    var formData = new FormData();
    formData.append("target_id", state.target_id);
    formData.append("collection_iri", state.collection_iri);

    for (var i = 0; i < state.files.length; i++) {
      formData.append("file", state.files[i]);
    }

    showLoading();
    $("#sword-step-5").hide();

    $.ajax({
      url: "/api/v1/contrib/sword/biblios/" + biblio_id + "/publish",
      method: "POST",
      data: formData,
      processData: false,
      contentType: false,
      success: function (receipt) {
        hideLoading();
        var html =
          '<div class="alert alert-success">' +
          '<h4><i class="fa fa-check"></i> ' + S.deposit_success + '</h4>' +
          "<p><strong>" + S.label_status + "</strong> " +
          receipt.status +
          "</p>";

        if (receipt.title) {
          html += "<p><strong>" + S.label_title + "</strong> " + receipt.title + "</p>";
        }
        if (receipt.treatment) {
          html +=
            "<p><strong>" + S.label_treatment + "</strong> " + receipt.treatment + "</p>";
        }
        if (receipt.alternate_url) {
          html +=
            '<p><a href="' +
            receipt.alternate_url +
            '" target="_blank">' + S.link_view_repository + '</a></p>';

          var desc = receipt.default_url_description || "";
          html +=
            "<hr/>" +
            '<div class="form-group">' +
            '  <label><input type="checkbox" id="sword-add-url" checked /> ' + S.checkbox_add_url + '</label>' +
            "</div>" +
            '<div id="sword-url-fields">' +
            '  <div class="form-group">' +
            '    <label for="sword-url-url">' + S.label_url + '</label>' +
            '    <input type="text" class="form-control" id="sword-url-url" value="' +
            receipt.alternate_url.replace(/"/g, "&quot;") +
            '" />' +
            "  </div>" +
            '  <div class="form-group">' +
            '    <label for="sword-url-description">' + S.label_description + '</label>' +
            '    <input type="text" class="form-control" id="sword-url-description" value="' +
            desc.replace(/"/g, "&quot;") +
            '" />' +
            "  </div>" +
            '  <span id="sword-url-result"></span>' +
            "</div>";
        }

        html += "</div>";
        $("#sword-result-content").html(html);
        $("#sword-step-result").show();

        if (receipt.alternate_url) {
          showFooter("url");

          // Toggle URL fields visibility
          $("#sword-add-url").on("change", function () {
            $("#sword-url-fields").toggle(this.checked);
            showFooter(this.checked ? "url" : "close");
          });

          // Save URL and close
          $("#sword-url-save-close").on("click", function () {
            var btn = $(this);
            btn.prop("disabled", true);
            $.ajax({
              url: "/api/v1/contrib/sword/biblios/" + biblio_id + "/urls",
              method: "POST",
              contentType: "application/json",
              data: JSON.stringify({
                url: $("#sword-url-url").val(),
                description: $("#sword-url-description").val(),
              }),
              success: function () {
                closeModal();
              },
              error: function (xhr) {
                var msg = S.error_save_url;
                try {
                  msg = JSON.parse(xhr.responseText).error || msg;
                } catch (e) {}
                $("#sword-url-result").html(
                  ' <span class="text-danger"><i class="fa fa-times"></i> ' +
                    msg +
                    "</span>",
                );
                btn.prop("disabled", false);
              },
            });
          });
        } else {
          showFooter("close");
        }
      },
      error: function (xhr) {
        hideLoading();
        var msg = S.error_deposit;
        try {
          var err = JSON.parse(xhr.responseText);
          if (err.error) {
            msg = $("<div/>").text(err.error).html();
          }
        } catch (e) {}
        showError(msg);
        $("#sword-step-5").show();
      },
    });
  }

  function showLoading() {
    $("#sword-loading").show();
  }

  function hideLoading() {
    $("#sword-loading").hide();
  }

  function showError(msg) {
    $("#sword-result-content").html(
      '<div class="alert alert-danger">' +
        '<i class="fa fa-exclamation-triangle"></i> ' +
        msg +
        "</div>",
    );
    $("#sword-step-result").show();
  }
});
