/*******************************************************************************
-- BÀI TẬP TỔNG HỢP: TỰ ĐỘNG HÓA KÊ ĐƠN & THANH TOÁN
-- Sinh viên thực hiện: Nguyễn Phát Đạt
-- Trường: Học viện Công nghệ Bưu chính Viễn thông (PTIT)
-- Nội dung: Quy trình khép kín từ kiểm tra kho, tính tiền đến cập nhật công nợ.
*******************************************************************************/

-- =============================================================================
-- PHẦN 1: KHỞI TẠO CẤU TRÚC DỮ LIỆU (DATABASE SETUP)
-- =============================================================================

-- Làm sạch môi trường trước khi khởi tạo
DROP TABLE IF EXISTS Patient_Invoices;
DROP TABLE IF EXISTS Medicines;

-- 1. Bảng Medicines: Quản lý danh mục thuốc và tồn kho
CREATE TABLE Medicines (
    medicine_id INT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price DECIMAL(15, 2) NOT NULL,
    stock INT NOT NULL
);

-- 2. Bảng Patient_Invoices: Quản lý công nợ bệnh nhân
CREATE TABLE Patient_Invoices (
    patient_id INT PRIMARY KEY,
    total_due DECIMAL(15, 2) DEFAULT 0
);

-- 3. Chèn dữ liệu mẫu để kiểm thử
INSERT INTO Medicines (medicine_id, name, price, stock) VALUES 
(1, 'Paracetamol 500mg', 5000, 100),
(2, 'Augmentin 625mg', 25000, 10),
(3, 'Vitamin C', 2000, 500);

INSERT INTO Patient_Invoices (patient_id, total_due) VALUES 
(101, 0.00),
(102, 150000.00);

-- =============================================================================
-- PHẦN 2: TRIỂN KHAI STORED PROCEDURE (CORE LOGIC)
-- =============================================================================

DROP PROCEDURE IF EXISTS ProcessPrescription;

DELIMITER //

CREATE PROCEDURE ProcessPrescription(
    IN p_PatientID INT,
    IN p_MedicineID INT,
    IN p_Quantity INT,
    IN p_DiscountCode VARCHAR(20),
    OUT p_StatusMessage VARCHAR(255)
)
BEGIN
    -- Sử dụng biến cục bộ để lưu trữ dữ liệu tạm thời
    DECLARE v_StockAvailable INT;
    DECLARE v_UnitPrice DECIMAL(15, 2);
    DECLARE v_TotalAmount DECIMAL(15, 2);
    DECLARE v_FinalAmount DECIMAL(15, 2);

    -- 1. Truy vấn thông tin thuốc hiện tại
    SELECT stock, price INTO v_StockAvailable, v_UnitPrice 
    FROM Medicines 
    WHERE medicine_id = p_MedicineID;

    -- 2. Kiểm tra lỗi Out of Stock (Bẫy 1)
    IF v_StockAvailable < p_Quantity THEN
        SET p_StatusMessage = 'Thất bại: Kho không đủ thuốc';
    
    ELSE
        -- 3. Tính toán chi phí cơ bản
        SET v_TotalAmount = p_Quantity * v_UnitPrice;

        -- 4. Áp dụng chính sách trợ giá (Mã giảm giá)
        -- Nếu mã rác hoặc NULL sẽ tự động rơi vào nhánh ELSE (giá gốc)
        IF p_DiscountCode = 'NV-RIKKEI' THEN
            SET v_FinalAmount = v_TotalAmount * 0.5; -- Giảm 50%
        ELSE
            SET v_FinalAmount = v_TotalAmount;
        END IF;

        -- 5. Thực thi chuỗi hành động cập nhật (Transaction-like)
        -- a. Trừ kho thuốc
        UPDATE Medicines 
        SET stock = stock - p_Quantity 
        WHERE medicine_id = p_MedicineID;

        -- b. Cộng dồn vào nợ bệnh nhân
        UPDATE Patient_Invoices 
        SET total_due = total_due + v_FinalAmount 
        WHERE patient_id = p_PatientID;

        -- 6. Trả về thông báo thành công
        SET p_StatusMessage = 'Thành công: Đã xử lý đơn thuốc';
    END IF;
END //

DELIMITER ;

-- =============================================================================
-- PHẦN 3: KỊCH BẢN KIỂM THỬ (TEST CASES)
-- =============================================================================

-- KỊCH BẢN 1: Kê đơn bình thường, không có mã giảm giá (Dùng giá gốc)
-- Kết quả mong đợi: Trừ 10 Paracetamol, cộng 50,000đ vào nợ BN 101.
CALL ProcessPrescription(101, 1, 10, NULL, @Status1);
SELECT @Status1 AS 'Result_1', stock AS 'Current_Stock', total_due 
FROM Medicines, Patient_Invoices 
WHERE medicine_id = 1 AND patient_id = 101;

-- KỊCH BẢN 2: Kê đơn có mã trợ giá 'NV-RIKKEI' (Giảm 50%)
-- Kết quả mong đợi: Trừ 2 Augmentin, cộng 25,000đ (thay vì 50,000đ) vào nợ BN 102.
CALL ProcessPrescription(102, 2, 2, 'NV-RIKKEI', @Status2);
SELECT @Status2 AS 'Result_2', stock AS 'Current_Stock', total_due 
FROM Medicines, Patient_Invoices 
WHERE medicine_id = 2 AND patient_id = 102;

-- KỊCH BẢN 3: Bẫy hết hàng (Số lượng kê vượt quá tồn kho)
-- Kết quả mong đợi: Thông báo lỗi, không có bất kỳ bảng nào bị thay đổi dữ liệu.
CALL ProcessPrescription(101, 2, 20, NULL, @Status3);
SELECT @Status3 AS 'Result_3';

-- KẾT THÚC FILE SQL